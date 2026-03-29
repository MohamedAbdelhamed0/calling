import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../models/call_model.dart';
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
    final discoveryState = ref.watch(networkDiscoveryStateProvider);
    final localUserId = ref.watch(localUserIdProvider);
    final usersOnNetwork = users.where((u) => u.id != localUserId).toList();
    final selectedCount = usersOnNetwork.where((u) => u.isSelected).length;

    ref.listen<CallState>(callStateProvider, (previous, next) {
      final wasRinging = previous?.status == CallStatus.ringing;
      final isRinging = next.status == CallStatus.ringing;

      if (!wasRinging && isRinging && context.mounted) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const CallScreen()),
        );
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Local Network'),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: () {
              ref.read(networkUsersProvider.notifier).retryDiscovery();
            },
            icon: const Icon(Icons.refresh),
            tooltip: 'Retry discovery',
          ),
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
                  decoration: BoxDecoration(
                    color: _statusColor(discoveryState),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${usersOnNetwork.length} ${usersOnNetwork.length == 1 ? 'person' : 'people'} on network',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    discoveryState.title,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.7),
                        ),
                  ),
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
            child: usersOnNetwork.isEmpty
                ? _buildEmptyState(context, ref, discoveryState)
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: users.length,
                    itemBuilder: (context, index) {
                      final user = users[index];
                      final isSelf = user.id == localUserId;

                      return UserTile(
                        user: user,
                        isSelf: isSelf,
                        onTap: isSelf
                            ? null
                            : () {
                                ref
                                    .read(networkUsersProvider.notifier)
                                    .toggleUserSelection(user.id);
                              },
                        onCall: isSelf
                            ? null
                            : () => _startSingleCall(context, ref, user),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: selectedCount >= 2
          ? FloatingActionButton.extended(
              onPressed: () => _startGroupCall(context, ref, localUserId),
              icon: const Icon(Icons.group_add),
              label: Text('Group Call ($selectedCount)'),
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  Color _statusColor(DiscoveryState discoveryState) {
    switch (discoveryState.kind) {
      case DiscoveryStateKind.initializing:
      case DiscoveryStateKind.searching:
        return Colors.orange;
      case DiscoveryStateKind.ready:
        return Colors.green;
      case DiscoveryStateKind.noResults:
        return Colors.grey;
      case DiscoveryStateKind.permissionDenied:
      case DiscoveryStateKind.error:
        return Colors.red;
    }
  }

  Widget _buildEmptyState(
    BuildContext context,
    WidgetRef ref,
    DiscoveryState discoveryState,
  ) {
    if (discoveryState.isSearching) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.wifi_find,
              size: 80,
              color:
                  Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              discoveryState.title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
            ),
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
          ],
        ),
      );
    }

    if (discoveryState.kind == DiscoveryStateKind.noResults) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.person_search,
                size: 72,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.45),
              ),
              const SizedBox(height: 16),
              Text(
                discoveryState.title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (discoveryState.details != null) ...[
                const SizedBox(height: 8),
                Text(
                  discoveryState.details!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.7),
                      ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () {
                  ref.read(networkUsersProvider.notifier).retryDiscovery();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    if (discoveryState.isError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.redAccent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          discoveryState.title,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  if (discoveryState.details != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SelectableText(
                        discoveryState.details!,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final textToCopy =
                              '${discoveryState.title}\n${discoveryState.details ?? ''}';
                          await Clipboard.setData(
                            ClipboardData(text: textToCopy.trim()),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Discovery error copied.'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy),
                        label: const Text('Copy error'),
                      ),
                      FilledButton.icon(
                        onPressed: () {
                          ref.read(networkUsersProvider.notifier).retryDiscovery();
                        },
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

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
            discoveryState.title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
          ),
        ],
      ),
    );
  }

  Future<void> _startSingleCall(
    BuildContext context,
    WidgetRef ref,
    UserModel user,
  ) async {
    final started = await ref.read(callStateProvider.notifier).startCall([user]);
    if (!context.mounted) {
      return;
    }

    if (!started) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to start call.')),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CallScreen()),
    );
  }

  Future<void> _startGroupCall(
    BuildContext context,
    WidgetRef ref,
    String localUserId,
  ) async {
    final selectedUsers = ref
        .read(networkUsersProvider)
        .where((u) => u.isSelected && u.id != localUserId)
        .toList();

    final started = await ref.read(callStateProvider.notifier).startCall(
          selectedUsers,
        );
    ref.read(networkUsersProvider.notifier).clearSelection();

    if (!context.mounted) {
      return;
    }

    if (!started) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to start group call.')),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CallScreen()),
    );
  }
}
