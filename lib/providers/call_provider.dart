import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/call_model.dart';
import '../models/user_model.dart';
import '../services/network_discovery_service.dart';
import '../services/permission_service.dart';
import '../services/signaling_service.dart';
import '../services/webrtc_service.dart';
import 'network_discovery_provider.dart';

final signalingServiceProvider = Provider<SignalingService>((ref) {
  final service = SignalingService();
  unawaited(service.startServer());

  final discoveryService = ref.read(networkDiscoveryServiceProvider);
  service.localUserId = discoveryService.userId;
  service.localUserName = discoveryService.userName;
  service.localIp = discoveryService.localIp;

  ref.onDispose(service.dispose);
  return service;
});

final webRTCServiceProvider = Provider<WebRTCService>((ref) {
  final signaling = ref.watch(signalingServiceProvider);
  final service = WebRTCService(signaling);
  unawaited(service.initialize());
  ref.onDispose(service.dispose);
  return service;
});

final callStateProvider = NotifierProvider<CallNotifier, CallState>(
  CallNotifier.new,
);

class CallNotifier extends Notifier<CallState> {
  late final WebRTCService _webrtcService;
  late final SignalingService _signalingService;
  late final NetworkDiscoveryService _discoveryService;
  final Map<String, dynamic> _pendingOffer = {};
  Timer? _durationTimer;
  StreamSubscription<Map<String, dynamic>>? _signalingSubscription;
  bool _initialized = false;

  @override
  CallState build() {
    _webrtcService = ref.watch(webRTCServiceProvider);
    _signalingService = ref.watch(signalingServiceProvider);
    _discoveryService = ref.watch(networkDiscoveryServiceProvider);

    ref.onDispose(() {
      _stopDurationTimer();
      _signalingSubscription?.cancel();
    });

    if (!_initialized) {
      _initialized = true;
      _syncLocalIdentity();
      _listenForSignaling();
    }

    return const CallState();
  }

  void _syncLocalIdentity() {
    _signalingService.localUserId = _discoveryService.userId;
    _signalingService.localUserName = _discoveryService.userName.isNotEmpty
        ? _discoveryService.userName
        : 'Phone ${_discoveryService.userId.substring(0, 6)}';
    _signalingService.localIp = _discoveryService.localIp;
  }

  void _listenForSignaling() {
    _signalingSubscription = _signalingService.messages.listen(
      (message) async {
        final type = message['type'] as String?;
        if (type == null) {
          return;
        }

        switch (type) {
          case 'offer':
            await _handleIncomingOffer(message);
            break;
          case 'call_end':
            _handleIncomingCallEnd(message);
            break;
          case 'call_rejected':
            _handleCallRejected(message);
            break;
        }
      },
    );
  }

  Future<void> _handleIncomingOffer(Map<String, dynamic> message) async {
    final caller = _extractCallerFromMessage(message);
    if (caller == null || caller.id == _discoveryService.userId) {
      return;
    }

    final incomingCallId = message['callId'] as String? ??
        DateTime.now().millisecondsSinceEpoch.toString();

    if (state.status != CallStatus.idle && state.callId != incomingCallId) {
      await _signalingService.sendMessage(caller, {
        'type': 'call_rejected',
        'callId': incomingCallId,
        'reason': 'busy',
      });
      return;
    }

    final participants = _parseIncomingParticipants(message, caller);

    _pendingOffer
      ..clear()
      ..addAll(message)
      ..['callId'] = incomingCallId;

    state = state.copyWith(
      status: CallStatus.ringing,
      participants: participants,
      duration: Duration.zero,
      callId: incomingCallId,
    );
  }

  void _handleIncomingCallEnd(Map<String, dynamic> message) {
    if (state.status == CallStatus.idle) {
      return;
    }

    final fromId = message['fromId'] as String?;
    if (fromId == null) {
      return;
    }

    final remaining = state.participants.where((u) => u.id != fromId).toList();
    if (remaining.isEmpty) {
      _stopDurationTimer();
      _pendingOffer.clear();
      state = const CallState();
      return;
    }

    state = state.copyWith(participants: remaining);
  }

  void _handleCallRejected(Map<String, dynamic> message) {
    if (state.status == CallStatus.idle) {
      return;
    }

    final fromId = message['fromId'] as String?;
    if (fromId == null) {
      return;
    }

    final remaining = state.participants.where((u) => u.id != fromId).toList();
    if (remaining.isEmpty) {
      _stopDurationTimer();
      state = const CallState();
      return;
    }

    state = state.copyWith(participants: remaining);
  }

  Future<bool> startCall(List<UserModel> participants) async {
    _syncLocalIdentity();
    final hasMicPermission =
        await PermissionService.ensureMicrophonePermission();
    if (!hasMicPermission) {
      return false;
    }

    final filteredParticipants = _dedupeUsers(
      participants.where((u) => u.id != _discoveryService.userId).toList(),
    );
    if (filteredParticipants.isEmpty) {
      return false;
    }

    final callId = DateTime.now().millisecondsSinceEpoch.toString();

    await _webrtcService.setSpeakerEnabled(state.isSpeakerOn);

    state = state.copyWith(
      status: CallStatus.connecting,
      participants: filteredParticipants,
      duration: Duration.zero,
      callId: callId,
    );

    try {
      await _webrtcService.callUsers(
        filteredParticipants,
        _discoveryService.userId,
        localUserName: _signalingService.localUserName,
        localIp: _signalingService.localIp,
        callId: callId,
        participantsSnapshot: filteredParticipants,
      );

      if (!ref.mounted) {
        return false;
      }

      state = state.copyWith(status: CallStatus.connected);
      _startDurationTimer();
      return true;
    } catch (_) {
      if (!ref.mounted) {
        return false;
      }

      state = state.copyWith(status: CallStatus.ended);
      return false;
    }
  }

  Future<bool> acceptIncomingCall() async {
    if (state.status != CallStatus.ringing || _pendingOffer.isEmpty) {
      return false;
    }

    _syncLocalIdentity();
    final hasMicPermission =
        await PermissionService.ensureMicrophonePermission();
    if (!hasMicPermission) {
      return false;
    }

    state = state.copyWith(status: CallStatus.connecting);

    await _webrtcService.setSpeakerEnabled(state.isSpeakerOn);

    try {
      await _webrtcService
          .acceptIncomingOffer(Map<String, dynamic>.from(_pendingOffer));

      if (!ref.mounted) {
        return false;
      }

      state = state.copyWith(status: CallStatus.connected);
      _pendingOffer.clear();
      _startDurationTimer();
      return true;
    } catch (_) {
      if (!ref.mounted) {
        return false;
      }

      state = const CallState();
      _pendingOffer.clear();
      return false;
    }
  }

  Future<void> rejectIncomingCall() async {
    if (_pendingOffer.isEmpty) {
      state = const CallState();
      return;
    }

    final caller = _extractCallerFromMessage(_pendingOffer);
    if (caller != null) {
      await _signalingService.sendMessage(caller, {
        'type': 'call_rejected',
        'callId': _pendingOffer['callId'],
      });
    }

    _pendingOffer.clear();
    _stopDurationTimer();
    state = const CallState();
  }

  Future<bool> addParticipants(List<UserModel> participants) async {
    if (state.status != CallStatus.connected) {
      return false;
    }

    _syncLocalIdentity();
    final existingIds = state.participants.map((u) => u.id).toSet();
    final toAdd = _dedupeUsers(
      participants
          .where(
            (u) =>
                u.id != _discoveryService.userId && !existingIds.contains(u.id),
          )
          .toList(),
    );

    if (toAdd.isEmpty) {
      return false;
    }

    final previousParticipants = state.participants;
    final updatedParticipants = <UserModel>[...previousParticipants, ...toAdd];
    final callId =
        state.callId ?? DateTime.now().millisecondsSinceEpoch.toString();
    state = state.copyWith(participants: updatedParticipants, callId: callId);

    try {
      await _webrtcService.callUsers(
        toAdd,
        _discoveryService.userId,
        localUserName: _signalingService.localUserName,
        localIp: _signalingService.localIp,
        callId: callId,
        participantsSnapshot: updatedParticipants,
      );
      return true;
    } catch (_) {
      if (!ref.mounted) {
        return false;
      }

      state = state.copyWith(participants: previousParticipants);
      return false;
    }
  }

  List<UserModel> _parseIncomingParticipants(
    Map<String, dynamic> message,
    UserModel caller,
  ) {
    final users = <UserModel>[caller];
    final rawParticipants = message['participants'];
    if (rawParticipants is List) {
      for (final raw in rawParticipants) {
        if (raw is! Map) {
          continue;
        }

        final id = raw['id'] as String?;
        if (id == null || id == _discoveryService.userId) {
          continue;
        }

        users.add(
          UserModel(
            id: id,
            name: raw['name'] as String? ?? 'Unknown',
            ipAddress: raw['ipAddress'] as String? ?? '',
            port: (raw['port'] as num?)?.toInt() ??
                SignalingService.signalingPort,
          ),
        );
      }
    }

    return _dedupeUsers(users);
  }

  UserModel? _extractCallerFromMessage(Map<String, dynamic> message) {
    final fromId = message['fromId'] as String?;
    if (fromId == null) {
      return null;
    }

    return UserModel(
      id: fromId,
      name: message['fromName'] as String? ??
          message['callerName'] as String? ??
          'Unknown',
      ipAddress:
          message['fromIp'] as String? ?? message['callerIp'] as String? ?? '',
      port: (message['fromPort'] as num?)?.toInt() ??
          (message['callerPort'] as num?)?.toInt() ??
          SignalingService.signalingPort,
    );
  }

  List<UserModel> _dedupeUsers(List<UserModel> users) {
    final byId = <String, UserModel>{};
    for (final user in users) {
      if (user.id == _discoveryService.userId) {
        continue;
      }
      byId[user.id] = user;
    }
    return byId.values.toList();
  }

  void _startDurationTimer() {
    _stopDurationTimer();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (ref.mounted) {
        state = state.copyWith(
          duration: state.duration + const Duration(seconds: 1),
        );
      }
    });
  }

  void _stopDurationTimer() {
    _durationTimer?.cancel();
    _durationTimer = null;
  }

  void toggleMute() {
    final newMuteState = !state.isMuted;
    _webrtcService.toggleMute(newMuteState);
    state = state.copyWith(isMuted: newMuteState);
  }

  void toggleSpeaker() {
    final newSpeakerState = !state.isSpeakerOn;
    unawaited(_webrtcService.setSpeakerEnabled(newSpeakerState));
    state = state.copyWith(isSpeakerOn: newSpeakerState);
  }

  Future<void> endCall() async {
    _stopDurationTimer();
    final participants = state.participants;

    await _webrtcService.endCall();

    for (final participant in participants) {
      if (participant.id == _discoveryService.userId) {
        continue;
      }

      await _signalingService.sendMessage(participant, {
        'type': 'call_end',
        'callId': state.callId,
      });
    }

    _pendingOffer.clear();
    state = const CallState();
  }
}
