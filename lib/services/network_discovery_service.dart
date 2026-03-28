import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../models/user_model.dart';

class NetworkDiscoveryService {
  static const int broadcastPort = 4545;
  static const int signalingPort = 4546;
  static const String multicastGroup = '239.1.1.1';

  RawDatagramSocket? _socket;
  final String _userId = const Uuid().v4();
  String _userName = '';
  Timer? _broadcastTimer;
  Timer? _cleanupTimer;
  final _usersController = StreamController<Map<String, UserModel>>.broadcast();
  final Map<String, UserModel> _discoveredUsers = {};
  final Map<String, DateTime> _lastSeen = {};

  Stream<Map<String, UserModel>> get usersStream => _usersController.stream;
  String get userId => _userId;

  Future<void> startDiscovery(String userName) async {
    _userName = userName;

    _socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      broadcastPort,
      reuseAddress: true,
      reusePort: true,
    );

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

    _broadcastTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _broadcastPresence(),
    );
    _broadcastPresence();

    _cleanupTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _cleanStaleUsers(),
    );
  }

  void _broadcastPresence() async {
    if (_socket == null) {
      return;
    }

    final localIp = await _getLocalIp();
    final message = jsonEncode({
      'type': 'presence',
      'id': _userId,
      'name': _userName,
      'ip': localIp,
      'port': signalingPort,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });

    final data = utf8.encode(message);

    try {
      _socket!.send(data, InternetAddress(multicastGroup), broadcastPort);
    } catch (_) {}

    try {
      _socket!.send(data, InternetAddress('255.255.255.255'), broadcastPort);
    } catch (_) {}
  }

  void _handleIncoming(Datagram datagram) {
    try {
      final message = jsonDecode(utf8.decode(datagram.data));

      if (message['type'] == 'presence' && message['id'] != _userId) {
        final user = UserModel(
          id: message['id'] as String,
          name: message['name'] as String,
          ipAddress: message['ip'] as String,
          port: message['port'] as int,
        );

        _discoveredUsers[user.id] = user;
        _lastSeen[user.id] = DateTime.now();
        _usersController.add(Map.from(_discoveredUsers));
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
      _usersController.add(Map.from(_discoveredUsers));
    }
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
    _broadcastTimer?.cancel();
    _cleanupTimer?.cancel();
    _socket?.close();
    _usersController.close();
  }
}
