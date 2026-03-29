import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/user_model.dart';
import '../services/network_discovery_service.dart';
import '../services/permission_service.dart';

enum DiscoveryStateKind {
  initializing,
  searching,
  ready,
  noResults,
  permissionDenied,
  error,
}

class DiscoveryState {
  final DiscoveryStateKind kind;
  final String title;
  final String? details;

  const DiscoveryState._({
    required this.kind,
    required this.title,
    this.details,
  });

  const DiscoveryState.initializing()
      : this._(
          kind: DiscoveryStateKind.initializing,
          title: 'Starting local discovery...',
        );

  const DiscoveryState.searching()
      : this._(
          kind: DiscoveryStateKind.searching,
          title: 'Searching for people on your network...',
        );

  const DiscoveryState.ready()
      : this._(
          kind: DiscoveryStateKind.ready,
          title: 'People found on your network.',
        );

  const DiscoveryState.noResults()
      : this._(
          kind: DiscoveryStateKind.noResults,
          title: 'No people found yet.',
          details:
              'Make sure other phones use the same Wi-Fi and the app is open.',
        );

  const DiscoveryState.permissionDenied({String? details})
      : this._(
          kind: DiscoveryStateKind.permissionDenied,
          title: 'Permissions are required for discovery.',
          details: details,
        );

  const DiscoveryState.error({required String title, String? details})
      : this._(
          kind: DiscoveryStateKind.error,
          title: title,
          details: details,
        );

  bool get isSearching =>
      kind == DiscoveryStateKind.initializing ||
      kind == DiscoveryStateKind.searching;

  bool get isError =>
      kind == DiscoveryStateKind.permissionDenied ||
      kind == DiscoveryStateKind.error;
}

final networkDiscoveryServiceProvider =
    Provider<NetworkDiscoveryService>((ref) {
  final service = NetworkDiscoveryService();
  ref.onDispose(service.dispose);
  return service;
});

final networkDiscoveryStateProvider =
    NotifierProvider<NetworkDiscoveryStateNotifier, DiscoveryState>(
  NetworkDiscoveryStateNotifier.new,
);

class NetworkDiscoveryStateNotifier extends Notifier<DiscoveryState> {
  @override
  DiscoveryState build() {
    return const DiscoveryState.initializing();
  }

  void setState(DiscoveryState newState) {
    state = newState;
  }
}

final networkUsersProvider =
    NotifierProvider<NetworkUsersNotifier, List<UserModel>>(
  NetworkUsersNotifier.new,
);

class NetworkUsersNotifier extends Notifier<List<UserModel>> {
  late final NetworkDiscoveryService _service;
  StreamSubscription<Map<String, UserModel>>? _subscription;
  StreamSubscription<String>? _errorSubscription;
  _DiscoveryLifecycleObserver? _lifecycleObserver;
  bool _observerAttached = false;
  bool _started = false;
  DateTime? _searchStartedAt;
  Timer? _searchTimeoutTimer;

  @override
  List<UserModel> build() {
    _service = ref.watch(networkDiscoveryServiceProvider);

    _lifecycleObserver ??= _DiscoveryLifecycleObserver((isActive) {
      _service.setAppActive(isActive);
    });

    if (!_observerAttached) {
      WidgetsBinding.instance.addObserver(_lifecycleObserver!);
      _observerAttached = true;
    }

    final currentState = WidgetsBinding.instance.lifecycleState;
    _service.setAppActive(
        currentState == null || currentState == AppLifecycleState.resumed);

    ref.onDispose(() {
      final observer = _lifecycleObserver;
      if (observer != null) {
        WidgetsBinding.instance.removeObserver(observer);
      }
      _observerAttached = false;
      _subscription?.cancel();
      _errorSubscription?.cancel();
      _searchTimeoutTimer?.cancel();
    });

    _errorSubscription ??= _service.errorsStream.listen((errorMessage) {
      _searchTimeoutTimer?.cancel();
      _setDiscoveryState(
        DiscoveryState.error(
          title: 'Discovery failed on this device/network.',
          details: errorMessage,
        ),
      );
    });

    if (!_started) {
      _started = true;
      unawaited(
        Future<void>.microtask(() async {
          if (!ref.mounted) {
            return;
          }

          await _startDiscovery();
        }),
      );
    }

    return <UserModel>[];
  }

  Future<void> _startDiscovery({bool forceRestart = false}) async {
    _setDiscoveryState(const DiscoveryState.searching());

    final hasPermission = await PermissionService.ensureDiscoveryPermissions();
    if (!hasPermission) {
      _setDiscoveryState(
        const DiscoveryState.permissionDenied(
          details:
              'Location and Nearby Wi-Fi permissions were denied. Allow them in system settings.',
        ),
      );
      return;
    }

    final deviceName = await _resolveDeviceName();
    try {
      if (forceRestart) {
        await _service.restartDiscovery(deviceName);
      } else {
        await _service.startDiscovery(deviceName);
      }
    } catch (error) {
      _setDiscoveryState(
        DiscoveryState.error(
          title: 'Unable to start local discovery.',
          details: '$error',
        ),
      );
      return;
    }

    _searchStartedAt = DateTime.now();
    _scheduleSearchTimeout();

    _subscription?.cancel();

    _subscription =
        _service.usersStream.listen((Map<String, UserModel> usersMap) {
      state = usersMap.values.toList();

      if (state.isNotEmpty) {
        _searchTimeoutTimer?.cancel();
        _setDiscoveryState(const DiscoveryState.ready());
      } else {
        _updateEmptySearchState();
      }
    });
  }

  void _scheduleSearchTimeout() {
    _searchTimeoutTimer?.cancel();
    _searchTimeoutTimer = Timer(const Duration(seconds: 15), () {
      if (!ref.mounted || state.isNotEmpty) {
        return;
      }

      final currentState = ref.read(networkDiscoveryStateProvider);
      if (currentState.isError) {
        return;
      }

      _setDiscoveryState(const DiscoveryState.noResults());
    });
  }

  void _updateEmptySearchState() {
    final currentState = ref.read(networkDiscoveryStateProvider);
    if (currentState.isError) {
      return;
    }

    final startedAt = _searchStartedAt;
    if (startedAt == null ||
        DateTime.now().difference(startedAt) < const Duration(seconds: 15)) {
      _setDiscoveryState(const DiscoveryState.searching());
      return;
    }

    _setDiscoveryState(const DiscoveryState.noResults());
  }

  void _setDiscoveryState(DiscoveryState state) {
    ref.read(networkDiscoveryStateProvider.notifier).setState(state);
  }

  Future<void> retryDiscovery() async {
    await _startDiscovery(forceRestart: true);
  }

  Future<String> _resolveDeviceName() async {
    try {
      if (Platform.isAndroid) {
        final info = await DeviceInfoPlugin().androidInfo;
        final brand = info.brand.trim();
        final model = info.model.trim();

        if (brand.isNotEmpty && model.isNotEmpty) {
          return '$brand $model';
        }

        if (model.isNotEmpty) {
          return model;
        }
      }
    } catch (_) {
      // Fall through to fallback naming.
    }

    return 'Phone ${_service.userId.substring(0, 6)}';
  }

  void toggleUserSelection(String userId) {
    state = state
        .map(
          (user) => user.id == userId
              ? user.copyWith(isSelected: !user.isSelected)
              : user,
        )
        .toList();
  }

  void clearSelection() {
    state = state.map((user) => user.copyWith(isSelected: false)).toList();
  }
}

final selectedUsersCountProvider = Provider<int>((ref) {
  final users = ref.watch(networkUsersProvider);
  return users.where((u) => u.isSelected).length;
});

final localUserIdProvider = Provider<String>((ref) {
  return ref.watch(networkDiscoveryServiceProvider).userId;
});

final localUserNameProvider = Provider<String>((ref) {
  return ref.watch(networkDiscoveryServiceProvider).userName;
});

final localUserIpProvider = Provider<String>((ref) {
  return ref.watch(networkDiscoveryServiceProvider).localIp;
});

class _DiscoveryLifecycleObserver extends WidgetsBindingObserver {
  final void Function(bool isActive) onLifecycleChanged;

  _DiscoveryLifecycleObserver(this.onLifecycleChanged);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isActive = state == AppLifecycleState.resumed;
    onLifecycleChanged(isActive);
  }
}
