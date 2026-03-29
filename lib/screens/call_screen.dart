import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/call_model.dart';
import '../models/user_model.dart';
import '../providers/call_provider.dart';
import '../providers/network_discovery_provider.dart';
import '../widgets/call_controls.dart';

class CallScreen extends ConsumerWidget {
  const CallScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final callState = ref.watch(callStateProvider);
    final users = ref.watch(networkUsersProvider);
    final localUserId = ref.watch(localUserIdProvider);
    final inCallUserIds = callState.participants.map((u) => u.id).toSet();
    final addableParticipants = users
        .where(
          (user) => user.id != localUserId && !inCallUserIds.contains(user.id),
        )
        .toList();

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(),
            _buildCallStatus(context, callState),
            const SizedBox(height: 40),
            _buildParticipants(context, callState),
            const Spacer(flex: 2),
            if (callState.status == CallStatus.connected)
              _buildDuration(context, callState),
            if (callState.status == CallStatus.connected &&
                addableParticipants.isNotEmpty) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => _showAddParticipantSheet(
                  context,
                  ref,
                  addableParticipants,
                ),
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Add Participant'),
              ),
            ],
            const SizedBox(height: 40),
            if (callState.status == CallStatus.ringing)
              _buildIncomingCallActions(context, ref)
            else
              CallControls(
                isMuted: callState.isMuted,
                isSpeakerOn: callState.isSpeakerOn,
                onMuteToggle: () {
                  ref.read(callStateProvider.notifier).toggleMute();
                },
                onSpeakerToggle: () {
                  ref.read(callStateProvider.notifier).toggleSpeaker();
                },
                onEndCall: () async {
                  await ref.read(callStateProvider.notifier).endCall();
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            const SizedBox(height: 50),
          ],
        ),
      ),
    );
  }

  Widget _buildIncomingCallActions(BuildContext context, WidgetRef ref) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        ElevatedButton.icon(
          onPressed: () async {
            await ref.read(callStateProvider.notifier).rejectIncomingCall();
            if (context.mounted) {
              Navigator.of(context).pop();
            }
          },
          icon: const Icon(Icons.call_end),
          label: const Text('Reject'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          ),
        ),
        ElevatedButton.icon(
          onPressed: () async {
            final accepted =
                await ref.read(callStateProvider.notifier).acceptIncomingCall();
            if (!accepted && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Unable to accept call.')),
              );
            }
          },
          icon: const Icon(Icons.call),
          label: const Text('Accept'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          ),
        ),
      ],
    );
  }

  Future<void> _showAddParticipantSheet(
    BuildContext context,
    WidgetRef ref,
    List<UserModel> addableParticipants,
  ) async {
    final selectedUser = await showModalBottomSheet<UserModel>(
      context: context,
      backgroundColor: const Color(0xFF242444),
      builder: (context) {
        return SafeArea(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: addableParticipants.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final user = addableParticipants[index];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.blueAccent.withValues(alpha: 0.3),
                  child: Text(
                    user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                title: Text(
                  user.name,
                  style: const TextStyle(color: Colors.white),
                ),
                subtitle: Text(
                  user.ipAddress,
                  style: const TextStyle(color: Colors.white54),
                ),
                trailing: const Icon(Icons.add, color: Colors.white70),
                onTap: () => Navigator.of(context).pop(user),
              );
            },
          ),
        );
      },
    );

    if (selectedUser == null) {
      return;
    }

    final added =
        await ref.read(callStateProvider.notifier).addParticipants([selectedUser]);
    if (!added && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to add participant.')),
      );
    }
  }

  Widget _buildCallStatus(BuildContext context, CallState callState) {
    late final String statusText;
    late final Color statusColor;

    switch (callState.status) {
      case CallStatus.connecting:
        statusText = 'Connecting...';
        statusColor = Colors.orange;
      case CallStatus.ringing:
        statusText = 'Incoming Call...';
        statusColor = Colors.blue;
      case CallStatus.connected:
        statusText = 'Connected';
        statusColor = Colors.green;
      case CallStatus.ended:
        statusText = 'Call Ended';
        statusColor = Colors.red;
      case CallStatus.idle:
        statusText = '';
        statusColor = Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: statusColor.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (callState.status == CallStatus.connecting)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          if (callState.status == CallStatus.ringing)
            const Icon(
              Icons.phone_in_talk,
              size: 14,
              color: Colors.blue,
            ),
          if (callState.status == CallStatus.connected)
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
              ),
            ),
          const SizedBox(width: 8),
          Text(
            statusText,
            style: TextStyle(
              color: statusColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParticipants(BuildContext context, CallState callState) {
    final participants = callState.participants;
    final isGroup = participants.length > 1;

    return Column(
      children: [
        if (isGroup)
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: participants
                .map(
                  (user) => Column(
                    children: [
                      CircleAvatar(
                        radius: 35,
                        backgroundColor:
                            Colors.blueAccent.withValues(alpha: 0.3),
                        child: Text(
                          user.name.isNotEmpty
                              ? user.name[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        user.name,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                )
                .toList(),
          )
        else if (participants.isNotEmpty)
          Column(
            children: [
              CircleAvatar(
                radius: 60,
                backgroundColor: Colors.blueAccent.withValues(alpha: 0.3),
                child: Text(
                  participants.first.name.isNotEmpty
                      ? participants.first.name[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                participants.first.name,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        if (isGroup) ...[
          const SizedBox(height: 16),
          Text(
            'Group Call . ${participants.length} participants',
            style: const TextStyle(
              fontSize: 16,
              color: Colors.white54,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDuration(BuildContext context, CallState callState) {
    final minutes =
        callState.duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds =
        callState.duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = callState.duration.inHours;

    return Text(
      hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds',
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w300,
        color: Colors.white70,
        letterSpacing: 2,
      ),
    );
  }
}
