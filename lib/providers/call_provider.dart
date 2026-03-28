import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/call_model.dart';
import '../models/user_model.dart';
import '../services/signaling_service.dart';
import '../services/webrtc_service.dart';
import 'network_discovery_provider.dart';

final signalingServiceProvider = Provider<SignalingService>((ref) {
  final service = SignalingService();
  unawaited(service.startServer());

  final discoveryService = ref.read(networkDiscoveryServiceProvider);
  service.localUserId = discoveryService.userId;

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

final callStateProvider = StateNotifierProvider<CallNotifier, CallState>((ref) {
  final webrtcService = ref.watch(webRTCServiceProvider);
  final signalingService = ref.watch(signalingServiceProvider);
  final discoveryService = ref.watch(networkDiscoveryServiceProvider);

  return CallNotifier(webrtcService, signalingService, discoveryService.userId);
});

class CallNotifier extends StateNotifier<CallState> {
  final WebRTCService _webrtcService;
  final SignalingService _signalingService;
  final String _localUserId;
  Timer? _durationTimer;
  StreamSubscription<Map<String, dynamic>>? _signalingSubscription;

  CallNotifier(
    this._webrtcService,
    this._signalingService,
    this._localUserId,
  ) : super(const CallState()) {
    _listenForIncomingCalls();
  }

  void _listenForIncomingCalls() {
    _signalingSubscription = _signalingService.messages.listen((message) {
      if (message['type'] == 'offer' && state.status == CallStatus.idle) {
        state = state.copyWith(
          status: CallStatus.connecting,
          participants: [
            UserModel(
              id: message['fromId'] as String,
              name: message['callerName'] as String? ?? 'Unknown',
              ipAddress: '',
              port: 0,
            ),
          ],
        );

        _startDurationTimer();
        Future<void>.delayed(const Duration(seconds: 1), () {
          if (mounted) {
            state = state.copyWith(status: CallStatus.connected);
          }
        });
      }
    });
  }

  Future<void> startCall(List<UserModel> participants) async {
    state = state.copyWith(
      status: CallStatus.connecting,
      participants: participants,
      callId: DateTime.now().millisecondsSinceEpoch.toString(),
    );

    try {
      await _webrtcService.callUsers(participants, _localUserId);
      state = state.copyWith(status: CallStatus.connected);
      _startDurationTimer();
    } catch (_) {
      state = state.copyWith(status: CallStatus.ended);
    }
  }

  void _startDurationTimer() {
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        state = state.copyWith(
          duration: state.duration + const Duration(seconds: 1),
        );
      }
    });
  }

  void toggleMute() {
    final newMuteState = !state.isMuted;
    _webrtcService.toggleMute(newMuteState);
    state = state.copyWith(isMuted: newMuteState);
  }

  void toggleSpeaker() {
    state = state.copyWith(isSpeakerOn: !state.isSpeakerOn);
  }

  Future<void> endCall() async {
    _durationTimer?.cancel();
    await _webrtcService.endCall();

    for (final participant in state.participants) {
      await _signalingService.sendMessage(participant, {
        'type': 'call_end',
      });
    }

    state = const CallState();
  }

  @override
  void dispose() {
    _durationTimer?.cancel();
    _signalingSubscription?.cancel();
    super.dispose();
  }
}
