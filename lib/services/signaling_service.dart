import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/user_model.dart';

class SignalingService {
  static const int signalingPort = 4546;

  ServerSocket? _server;
  final Map<String, Socket> _connections = {};
  final _messageController = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get messages => _messageController.stream;
  String localUserId = '';
  String localUserName = 'Unknown';
  String localIp = '';

  Future<void> startServer() async {
    _server = await ServerSocket.bind(
      InternetAddress.anyIPv4,
      signalingPort,
      shared: true,
    );
    _server!.listen(_handleClient);
  }

  void _handleClient(Socket client) {
    _attachSocket(client);
  }

  void _attachSocket(Socket socket) {
    var buffer = '';

    socket.listen(
      (List<int> data) {
        buffer += utf8.decode(data);

        while (buffer.contains('\n')) {
          final index = buffer.indexOf('\n');
          final messageStr = buffer.substring(0, index);
          buffer = buffer.substring(index + 1);

          try {
            final message = jsonDecode(messageStr) as Map<String, dynamic>;

            if (message.containsKey('fromId')) {
              _connections[message['fromId'] as String] = socket;
            }

            _messageController.add(message);
          } catch (_) {
            // Ignore malformed signaling messages.
          }
        }
      },
      onDone: () {
        _connections.removeWhere((_, Socket value) => value == socket);
      },
      onError: (_) {
        _connections.removeWhere((_, Socket value) => value == socket);
      },
    );
  }

  Future<bool> sendMessage(
    UserModel target,
    Map<String, dynamic> message,
  ) async {
    try {
      Socket? socket = _connections[target.id];

      if (socket == null) {
        if (target.ipAddress.isEmpty) {
          return false;
        }

        socket = await Socket.connect(
          target.ipAddress,
          target.port,
          timeout: const Duration(seconds: 5),
        );
        _connections[target.id] = socket;
        _attachSocket(socket);
      }

      final payload = Map<String, dynamic>.from(message)
        ..['fromId'] = localUserId
        ..['fromName'] = localUserName
        ..['fromIp'] = localIp
        ..['fromPort'] = signalingPort;

      final data = '${jsonEncode(payload)}\n';
      socket.write(data);
      await socket.flush();
      return true;
    } catch (_) {
      _connections.remove(target.id);
      return false;
    }
  }

  Future<void> sendToAll(
    List<UserModel> targets,
    Map<String, dynamic> message,
  ) async {
    for (final target in targets) {
      await sendMessage(target, message);
    }
  }

  void dispose() {
    for (final socket in _connections.values) {
      socket.destroy();
    }
    _connections.clear();
    _server?.close();
    _messageController.close();
  }
}
