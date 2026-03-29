import 'package:flutter/services.dart';

class MulticastLockService {
  static const MethodChannel _channel = MethodChannel('com.calling/multicast');

  static Future<bool> acquire() async {
    try {
      return await _channel.invokeMethod<bool>('acquire') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> release() async {
    try {
      await _channel.invokeMethod<void>('release');
    } catch (_) {
      // Ignore channel errors when platform side is not ready.
    }
  }
}
