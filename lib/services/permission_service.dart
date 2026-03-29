import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  static Future<bool> ensureDiscoveryPermissions() async {
    if (!Platform.isAndroid) {
      return true;
    }

    final locationGranted = await _requestPermission(
      Permission.locationWhenInUse,
    );
    final nearbyGranted = await _requestPermission(
      Permission.nearbyWifiDevices,
    );

    // Android 13+ can use nearby Wi-Fi permission, while older versions rely on
    // location permission for local discovery APIs.
    return locationGranted || nearbyGranted;
  }

  static Future<bool> ensureMicrophonePermission() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return true;
    }

    return _requestPermission(Permission.microphone);
  }

  static Future<bool> _requestPermission(Permission permission) async {
    try {
      final status = await permission.request();
      return status == PermissionStatus.granted ||
          status == PermissionStatus.limited;
    } catch (_) {
      return false;
    }
  }
}
