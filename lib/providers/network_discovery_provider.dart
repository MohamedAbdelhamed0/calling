import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/user_model.dart';
import '../services/network_discovery_service.dart';

final networkDiscoveryServiceProvider =
    Provider<NetworkDiscoveryService>((ref) {
  final service = NetworkDiscoveryService();
  ref.onDispose(service.dispose);
  return service;
});

final networkUsersProvider =
    StateNotifierProvider<NetworkUsersNotifier, List<UserModel>>((ref) {
  final service = ref.watch(networkDiscoveryServiceProvider);
  return NetworkUsersNotifier(service);
});

class NetworkUsersNotifier extends StateNotifier<List<UserModel>> {
  final NetworkDiscoveryService _service;
  StreamSubscription<Map<String, UserModel>>? _subscription;

  NetworkUsersNotifier(this._service) : super(<UserModel>[]) {
    _startDiscovery();
  }

  Future<void> _startDiscovery() async {
    await _service.startDiscovery('User_${_service.userId.substring(0, 6)}');
    _subscription =
        _service.usersStream.listen((Map<String, UserModel> usersMap) {
      state = usersMap.values.toList();
    });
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

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

final selectedUsersCountProvider = Provider<int>((ref) {
  final users = ref.watch(networkUsersProvider);
  return users.where((u) => u.isSelected).length;
});
