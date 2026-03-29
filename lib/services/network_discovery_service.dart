import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../models/user_model.dart';
import 'multicast_lock_service.dart';

class NetworkDiscoveryService {
  static const int broadcastPort = 4545;
  static const int signalingPort = 4546;
  static const String multicastGroup = '239.1.1.1';
  static const Duration _unicastProbeInterval = Duration(seconds: 10);

  RawDatagramSocket? _socket;
  final String _userId = const Uuid().v4();
  String _userName = '';
  String _localIp = '0.0.0.0';
  String? _subnetBroadcastIp;
  bool _canUseMulticast = true;
  bool _canUseSubnetBroadcast = true;
  bool _canUseGlobalBroadcast = true;
  bool _isAppActive = true;
  bool _isRebinding = false;
  bool _isStarted = false;
  Timer? _broadcastTimer;
  Timer? _unicastProbeTimer;
  Timer? _cleanupTimer;
  final _usersController = StreamController<Map<String, UserModel>>.broadcast();
  final _errorsController = StreamController<String>.broadcast();
  final Map<String, UserModel> _discoveredUsers = {};
  final Map<String, DateTime> _lastSeen = {};
  String? _lastReportedError;

  Stream<Map<String, UserModel>> get usersStream => _usersController.stream;
  Stream<String> get errorsStream => _errorsController.stream;
  String get userId => _userId;
  String get userName => _userName;
  String get localIp => _localIp;

  Future<void> startDiscovery(String userName) async {
    if (_isStarted) {
      return;
    }

    _isStarted = true;
    _userName = userName;
    _localIp = await _getLocalIp();
    _subnetBroadcastIp = _calculateSubnetBroadcast(_localIp);
    _canUseMulticast = true;
    _canUseSubnetBroadcast = true;
    _canUseGlobalBroadcast = true;
    _lastReportedError = null;

    final lockAcquired = await MulticastLockService.acquire();
    if (!lockAcquired) {
      _reportError('Failed to acquire Android multicast lock.');
    }

    try {
      final preferredAddress =
          _localIp != '0.0.0.0' ? InternetAddress.tryParse(_localIp) : null;

      if (preferredAddress != null) {
        try {
          _socket = await _bindSocket(preferredAddress);
        } catch (_) {
          // Fallback to wildcard bind when interface-specific bind is rejected.
        }
      }

      _socket ??= await _bindSocket(InternetAddress.anyIPv4);
    } catch (error) {
      _isStarted = false;
      _reportError('Failed to start discovery socket: $error');
      unawaited(MulticastLockService.release());
      rethrow;
    }

    _socket!.broadcastEnabled = true;
    _socket!.multicastLoopback = false;

    try {
      _socket!.joinMulticast(InternetAddress(multicastGroup));
    } catch (_) {
      // Fallback to subnet broadcast when multicast is unavailable.
    }

    _socket!.listen((RawSocketEvent event) {
      if (event == RawSocketEvent.read) {
        final datagram = _socket!.receive();
        if (datagram != null) {
          _handleIncoming(datagram);
        }
      }
    });

    _startBroadcastTimer();
    _broadcastPresenceSafe();

    _cleanupTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _cleanStaleUsers(),
    );
  }

  Future<void> restartDiscovery(String userName) async {
    _stopDiscoverySession(clearUsers: true);
    _isStarted = false;
    await startDiscovery(userName);
  }

  void _startBroadcastTimer() {
    _broadcastTimer?.cancel();
    _unicastProbeTimer?.cancel();
    if (!_isStarted || !_isAppActive) {
      return;
    }

    _broadcastTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _broadcastPresenceSafe(),
    );

    _unicastProbeTimer = Timer.periodic(
      _unicastProbeInterval,
      (_) => _sendUnicastPresenceProbeSafe(),
    );
  }

  void setAppActive(bool isActive) {
    if (!_isStarted || _isAppActive == isActive) {
      return;
    }

    _isAppActive = isActive;
    if (!_isAppActive) {
      _broadcastTimer?.cancel();
      _broadcastTimer = null;
      _unicastProbeTimer?.cancel();
      _unicastProbeTimer = null;
      return;
    }

    _startBroadcastTimer();
    _broadcastPresenceSafe();
  }

  void _broadcastPresenceSafe() {
    runZonedGuarded(
      _broadcastPresence,
      (error, _) {
        // Keep discovery timer stable even if OEM network stack throws outside
        // synchronous Dart try/catch boundaries.
        _reportError('Unhandled discovery broadcast error: $error');
      },
    );
  }

  void _broadcastPresence() {
    if (_socket == null || !_isStarted) {
      return;
    }

    if (!_isAppActive) {
      return;
    }

    if (_localIp == '0.0.0.0') {
      unawaited(_refreshLocalIp());
      return;
    }

    if (_isSocketBoundToWildcard()) {
      unawaited(_rebindSocketToLocalIp());
      return;
    }

    final data = utf8.encode(_buildPresenceJson());

    if (_canUseMulticast) {
      _canUseMulticast = _trySend(data, multicastGroup);
    }

    if (_canUseSubnetBroadcast && _subnetBroadcastIp != null) {
      _canUseSubnetBroadcast = _trySend(data, _subnetBroadcastIp!);
    }

    if (_canUseGlobalBroadcast) {
      _canUseGlobalBroadcast = _trySend(data, '255.255.255.255');
    }

    if (_discoveredUsers.isEmpty) {
      _sendUnicastPresenceProbeSafe();
    }
  }

  void _sendUnicastPresenceProbeSafe() {
    runZonedGuarded(
      _sendUnicastPresenceProbe,
      (error, _) {
        _reportError('Unhandled discovery unicast probe error: $error');
      },
    );
  }

  void _sendUnicastPresenceProbe() {
    final socket = _socket;
    if (socket == null || !_isStarted || !_isAppActive) {
      return;
    }

    if (_localIp == '0.0.0.0') {
      return;
    }

    final segments = _localIp.split('.');
    if (segments.length != 4) {
      return;
    }

    final selfHost = int.tryParse(segments[3]);
    if (selfHost == null) {
      return;
    }

    final prefix = '${segments[0]}.${segments[1]}.${segments[2]}';
    final data = utf8.encode(_buildPresenceJson());

    for (var host = 1; host <= 254; host++) {
      if (host == selfHost) {
        continue;
      }

      try {
        socket.send(data, InternetAddress('$prefix.$host'), broadcastPort);
      } catch (_) {
        // Ignore per-host send failures and continue probing the subnet.
      }
    }
  }

  String _buildPresenceJson() {
    return jsonEncode({
      'type': 'presence',
      'id': _userId,
      'name': _userName,
      'ip': _localIp,
      'port': signalingPort,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> _refreshLocalIp() async {
    final updatedIp = await _getLocalIp();
    if (!_isStarted) {
      return;
    }

    _localIp = updatedIp;
    _subnetBroadcastIp = _calculateSubnetBroadcast(_localIp);

    if (_localIp != '0.0.0.0' && _isSocketBoundToWildcard()) {
      await _rebindSocketToLocalIp();
    }
  }

  bool _isSocketBoundToWildcard() {
    final socket = _socket;
    if (socket == null) {
      return false;
    }

    return socket.address.address == InternetAddress.anyIPv4.address;
  }

  Future<void> _rebindSocketToLocalIp() async {
    if (_isRebinding || !_isStarted || _localIp == '0.0.0.0') {
      return;
    }

    final preferredAddress = InternetAddress.tryParse(_localIp);
    if (preferredAddress == null) {
      return;
    }

    _isRebinding = true;
    try {
      final oldSocket = _socket;
      final newSocket = await _bindSocket(preferredAddress);
      newSocket.broadcastEnabled = true;
      newSocket.multicastLoopback = false;

      try {
        newSocket.joinMulticast(InternetAddress(multicastGroup));
      } catch (_) {
        // Subnet/global broadcast can still work if multicast join fails.
      }

      newSocket.listen((RawSocketEvent event) {
        if (event == RawSocketEvent.read) {
          final datagram = newSocket.receive();
          if (datagram != null) {
            _handleIncoming(datagram);
          }
        }
      });

      _socket = newSocket;
      oldSocket?.close();
    } catch (_) {
      // Keep using the existing socket if rebinding fails.
    } finally {
      _isRebinding = false;
    }
  }

  Future<RawDatagramSocket> _bindSocket(InternetAddress address) async {
    if (Platform.isAndroid) {
      return RawDatagramSocket.bind(
        address,
        broadcastPort,
        reuseAddress: true,
        reusePort: false,
      );
    }

    try {
      return await RawDatagramSocket.bind(
        address,
        broadcastPort,
        reuseAddress: true,
        reusePort: true,
      );
    } on SocketException catch (error) {
      final unsupportedReusePort =
          (error.message.toLowerCase().contains('reuseport') ||
              error.message.toLowerCase().contains('not supported'));
      if (!unsupportedReusePort) {
        rethrow;
      }

      return RawDatagramSocket.bind(
        address,
        broadcastPort,
        reuseAddress: true,
        reusePort: false,
      );
    }
  }

  bool _trySend(List<int> data, String targetIp) {
    final socket = _socket;
    if (socket == null || !_isStarted) {
      return false;
    }

    try {
      final sentBytes = socket.send(
        data,
        InternetAddress(targetIp),
        broadcastPort,
      );
      return sentBytes > 0;
    } on SocketException catch (error) {
      if (error.osError?.errorCode == 1) {
        _reportError(
          'Android blocked some UDP broadcast packets (EPERM errno=1). Falling back to direct subnet probing.',
        );
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  String? _calculateSubnetBroadcast(String ip) {
    final segments = ip.split('.');
    if (segments.length != 4) {
      return null;
    }

    if (segments.any((segment) => int.tryParse(segment) == null)) {
      return null;
    }

    return '${segments[0]}.${segments[1]}.${segments[2]}.255';
  }

  void _handleIncoming(Datagram datagram) {
    try {
      final message = jsonDecode(utf8.decode(datagram.data));

      if (message['type'] == 'presence') {
        final incomingId = message['id'] as String?;
        if (incomingId == null || incomingId == _userId) {
          return;
        }

        final incomingIp = message['ip'] as String? ?? '';
        final incomingName = message['name'] as String? ?? 'Unknown Device';

        // Some devices can still receive their own broadcast packets.
        if (incomingIp == _localIp && incomingName == _userName) {
          return;
        }

        final user = UserModel(
          id: incomingId,
          name: incomingName,
          ipAddress: incomingIp,
          port: (message['port'] as num?)?.toInt() ?? signalingPort,
        );

        _discoveredUsers[user.id] = user;
        _lastSeen[user.id] = DateTime.now();
        _emitUsers();
      }
    } catch (_) {
      // Ignore malformed packets on the local network.
    }
  }

  void _cleanStaleUsers() {
    final now = DateTime.now();
    final staleIds = <String>[];

    _lastSeen.forEach((String id, DateTime lastSeen) {
      if (now.difference(lastSeen).inSeconds > 10) {
        staleIds.add(id);
      }
    });

    if (staleIds.isNotEmpty) {
      for (final id in staleIds) {
        _discoveredUsers.remove(id);
        _lastSeen.remove(id);
      }
      _emitUsers();
    }
  }

  void _emitUsers() {
    if (_usersController.isClosed) {
      return;
    }

    _usersController.add(Map.from(_discoveredUsers));
  }

  void _reportError(String message) {
    if (_errorsController.isClosed || _lastReportedError == message) {
      return;
    }

    _lastReportedError = message;
    _errorsController.add(message);
  }

  void _stopDiscoverySession({required bool clearUsers}) {
    _broadcastTimer?.cancel();
    _broadcastTimer = null;
    _unicastProbeTimer?.cancel();
    _unicastProbeTimer = null;
    _cleanupTimer?.cancel();
    _cleanupTimer = null;
    _socket?.close();
    _socket = null;

    if (clearUsers) {
      _discoveredUsers.clear();
      _lastSeen.clear();
      _emitUsers();
    }

    unawaited(MulticastLockService.release());
  }

  Future<String> _getLocalIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLinkLocal: false,
      );

      for (final interface in interfaces) {
        if (interface.name.toLowerCase().contains('lo')) {
          continue;
        }
        for (final addr in interface.addresses) {
          if (!addr.isLoopback) {
            return addr.address;
          }
        }
      }
    } catch (_) {}
    return '0.0.0.0';
  }

  void dispose() {
    _isStarted = false;
    _stopDiscoverySession(clearUsers: false);
    _usersController.close();
    _errorsController.close();
  }
}
