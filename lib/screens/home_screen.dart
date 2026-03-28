import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/user_model.dart';
import '../providers/call_provider.dart';
import '../providers/network_discovery_provider.dart';
import '../widgets/user_tile.dart';
import 'call_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(networkUsersProvider);
    final selectedCount = ref.watch(selectedUsersCountProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Local Network'),
        centerTitle: true,
        actions: [
          if (selectedCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                onPressed: () {
                  ref.read(networkUsersProvider.notifier).clearSelection();
                },
                child: const Text('Clear'),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
            ),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: Colors.green,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${users.length} ${users.length == 1 ? 'person' : 'people'} on network',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const Spacer(),
                if (selectedCount > 0)
                  Chip(
                    label: Text('$selectedCount selected'),
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    labelStyle: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: users.isEmpty
                ? _buildEmptyState(context)
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: users.length,
                    itemBuilder: (context, index) {
                      final user = users[index];
                      return UserTile(
                        user: user,
                        onTap: () {
                          ref
                              .read(networkUsersProvider.notifier)
                              .toggleUserSelection(user.id);
                        },
                        onCall: () => _startSingleCall(context, ref, user),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: selectedCount >= 2
          ? FloatingActionButton.extended(
              onPressed: () => _startGroupCall(context, ref),
              icon: const Icon(Icons.group_add),
              label: Text('Group Call ($selectedCount)'),
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.wifi_find,
            size: 80,
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            'Searching for people\non your network...',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
          ),
          const SizedBox(height: 24),
          const CircularProgressIndicator(),
        ],
      ),
    );
  }

  void _startSingleCall(BuildContext context, WidgetRef ref, UserModel user) {
    ref.read(callStateProvider.notifier).startCall([user]);
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CallScreen()),
    );
  }

  void _startGroupCall(BuildContext context, WidgetRef ref) {
    final selectedUsers =
        ref.read(networkUsersProvider).where((u) => u.isSelected).toList();

    ref.read(callStateProvider.notifier).startCall(selectedUsers);
    ref.read(networkUsersProvider.notifier).clearSelection();

    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CallScreen()),
    );
  }
}
