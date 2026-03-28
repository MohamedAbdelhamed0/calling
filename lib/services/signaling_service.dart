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

  Future<void> startServer() async {
    _server = await ServerSocket.bind(
      InternetAddress.anyIPv4,
      signalingPort,
      shared: true,
    );
    _server!.listen(_handleClient);
  }

  void _handleClient(Socket client) {
    var buffer = '';

    client.listen(
      (List<int> data) {
        buffer += utf8.decode(data);

        while (buffer.contains('\n')) {
          final index = buffer.indexOf('\n');
          final messageStr = buffer.substring(0, index);
          buffer = buffer.substring(index + 1);

          try {
            final message = jsonDecode(messageStr) as Map<String, dynamic>;

            if (message.containsKey('fromId')) {
              _connections[message['fromId'] as String] = client;
            }

            _messageController.add(message);
          } catch (_) {
            // Ignore malformed signaling messages.
          }
        }
      },
      onDone: () {
        _connections.removeWhere((_, Socket value) => value == client);
      },
      onError: (_) {
        _connections.removeWhere((_, Socket value) => value == client);
      },
    );
  }

  Future<void> sendMessage(
    UserModel target,
    Map<String, dynamic> message,
  ) async {
    try {
      Socket? socket = _connections[target.id];

      if (socket == null) {
        socket = await Socket.connect(target.ipAddress, signalingPort);
        _connections[target.id] = socket;
      }

      message['fromId'] = localUserId;
      final data = '${jsonEncode(message)}\n';
      socket.write(data);
      await socket.flush();
    } catch (_) {
      _connections.remove(target.id);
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
