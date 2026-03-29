import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../models/user_model.dart';
import 'signaling_service.dart';

class WebRTCService {
  final SignalingService _signaling;
  final Map<String, RTCPeerConnection> _peerConnections = {};
  final Map<String, MediaStream> _remoteStreams = {};
  final Map<String, UserModel> _peerUsers = {};
  MediaStream? _localStream;
  bool _speakerEnabled = false;
  StreamSubscription<Map<String, dynamic>>? _signalingSubscription;

  final _remoteStreamController =
      StreamController<Map<String, MediaStream>>.broadcast();

  Stream<Map<String, MediaStream>> get remoteStreams =>
      _remoteStreamController.stream;
  MediaStream? get localStream => _localStream;

  final Map<String, dynamic> _iceConfig = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
    ],
  };

  WebRTCService(this._signaling);

  Future<void> initialize() async {
    _signalingSubscription =
        _signaling.messages.listen(_handleSignalingMessage);
  }

  Future<void> startLocalAudio() async {
    if (_localStream != null) {
      return;
    }

    await _configureAudioSession();

    final mediaConstraints = {
      'audio': {
        // Keep classic + modern constraint keys for wider Android OEM
        // compatibility across different WebRTC wrappers.
        'mandatory': {
          'googEchoCancellation': true,
          'googNoiseSuppression': true,
          'googAutoGainControl': true,
          'googHighpassFilter': true,
        },
        'optional': [
          {'echoCancellation': true},
          {'noiseSuppression': true},
          {'autoGainControl': true},
        ],
      },
      'video': false,
    };
    _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
  }

  Future<void> _configureAudioSession() async {
    try {
      if (WebRTC.platformIsAndroid) {
        await Helper.setAndroidAudioConfiguration(
          AndroidAudioConfiguration(
            manageAudioFocus: true,
            androidAudioMode: AndroidAudioMode.inCommunication,
            androidAudioFocusMode: AndroidAudioFocusMode.gain,
            androidAudioStreamType: AndroidAudioStreamType.voiceCall,
            androidAudioAttributesUsageType:
                AndroidAudioAttributesUsageType.voiceCommunication,
            androidAudioAttributesContentType:
                AndroidAudioAttributesContentType.speech,
            forceHandleAudioRouting: true,
          ),
        );
      }

      if (WebRTC.platformIsIOS) {
        await Helper.ensureAudioSession();
      }

      await _applyPreferredAudioRoute();
    } catch (_) {
      // Keep call setup resilient even if an OEM blocks audio APIs.
    }
  }

  Future<void> setSpeakerEnabled(bool enabled) async {
    _speakerEnabled = enabled;
    await _applyPreferredAudioRoute();
  }

  Future<void> _applyPreferredAudioRoute() async {
    try {
      if (_speakerEnabled) {
        await Helper.setSpeakerphoneOnButPreferBluetooth();
      } else {
        await Helper.setSpeakerphoneOn(false);
      }
    } catch (_) {
      // Ignore route toggle failures on unsupported device stacks.
    }
  }

  Future<void> callUsers(
    List<UserModel> users,
    String localUserId, {
    required String localUserName,
    required String localIp,
    required String callId,
    required List<UserModel> participantsSnapshot,
  }) async {
    await startLocalAudio();
    final participantsPayload = participantsSnapshot
        .map(
          (participant) => {
            'id': participant.id,
            'name': participant.name,
            'ipAddress': participant.ipAddress,
            'port': participant.port,
          },
        )
        .toList(growable: false);

    for (final user in users) {
      if (_peerConnections.containsKey(user.id)) {
        continue;
      }

      _peerUsers[user.id] = user;
      final pc = await _createPeerConnection(user.id);

      for (final track in _localStream!.getAudioTracks()) {
        await pc.addTrack(track, _localStream!);
      }

      final offer = await pc.createOffer();
      await pc.setLocalDescription(offer);

      await _signaling.sendMessage(user, {
        'type': 'offer',
        'sdp': offer.sdp,
        'sdpType': offer.type,
        'callerId': localUserId,
        'callerName': localUserName,
        'callerIp': localIp,
        'callerPort': SignalingService.signalingPort,
        'callId': callId,
        'participants': participantsPayload,
      });
    }
  }

  Future<RTCPeerConnection> _createPeerConnection(String peerId) async {
    final existing = _peerConnections[peerId];
    if (existing != null) {
      return existing;
    }

    final pc = await createPeerConnection(_iceConfig);
    _peerConnections[peerId] = pc;

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      final target = _peerUsers[peerId];
      if (target != null) {
        _signaling.sendMessage(target, {
          'type': 'ice_candidate',
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        });
      }
    };

    pc.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        _remoteStreams[peerId] = event.streams[0];
        _remoteStreamController.add(Map.from(_remoteStreams));
        unawaited(_applyPreferredAudioRoute());
      }
    };

    pc.onConnectionState = (RTCPeerConnectionState state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateConnecting) {
        unawaited(_applyPreferredAudioRoute());
      }
    };

    pc.onIceConnectionState = (RTCIceConnectionState state) {
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        unawaited(_applyPreferredAudioRoute());
      }
    };

    return pc;
  }

  Future<void> acceptIncomingOffer(Map<String, dynamic> message) async {
    final fromId = message['fromId'] as String?;
    if (fromId == null) {
      return;
    }

    await startLocalAudio();
    _peerUsers[fromId] = UserModel(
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

    final pc = await _createPeerConnection(fromId);

    for (final track in _localStream!.getAudioTracks()) {
      await pc.addTrack(track, _localStream!);
    }

    await pc.setRemoteDescription(
      RTCSessionDescription(
        message['sdp'] as String,
        message['sdpType'] as String,
      ),
    );

    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);

    await _signaling.sendMessage(
      _peerUsers[fromId]!,
      {
        'type': 'answer',
        'sdp': answer.sdp,
        'sdpType': answer.type,
        'callId': message['callId'],
      },
    );
  }

  Future<void> _handleSignalingMessage(Map<String, dynamic> message) async {
    try {
      final type = message['type'] as String?;
      final fromId = message['fromId'] as String?;
      if (type == null || fromId == null) {
        return;
      }

      switch (type) {
        case 'answer':
          await _handleAnswer(fromId, message);
          break;
        case 'ice_candidate':
          await _handleIceCandidate(fromId, message);
          break;
        case 'call_end':
          await _handleCallEnd(fromId);
          break;
        case 'call_rejected':
          await _handleCallRejected(fromId);
          break;
      }
    } catch (e) {
      // Ignore malformed signaling payloads from peers.
    }
  }

  Future<void> _handleAnswer(
      String fromId, Map<String, dynamic> message) async {
    final pc = _peerConnections[fromId];
    if (pc != null) {
      await pc.setRemoteDescription(
        RTCSessionDescription(
          message['sdp'] as String,
          message['sdpType'] as String,
        ),
      );
    }
  }

  Future<void> _handleIceCandidate(
    String fromId,
    Map<String, dynamic> message,
  ) async {
    final pc = _peerConnections[fromId];
    if (pc != null) {
      await pc.addCandidate(
        RTCIceCandidate(
          message['candidate'] as String,
          message['sdpMid'] as String?,
          message['sdpMLineIndex'] as int?,
        ),
      );
    }
  }

  Future<void> _handleCallEnd(String fromId) async {
    await _peerConnections[fromId]?.close();
    _peerConnections.remove(fromId);
    _peerUsers.remove(fromId);
    _remoteStreams.remove(fromId);
    _remoteStreamController.add(Map.from(_remoteStreams));
  }

  Future<void> _handleCallRejected(String fromId) async {
    await _peerConnections[fromId]?.close();
    _peerConnections.remove(fromId);
    _peerUsers.remove(fromId);
    _remoteStreams.remove(fromId);
    _remoteStreamController.add(Map.from(_remoteStreams));
  }

  void toggleMute(bool mute) {
    for (final track
        in _localStream?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      track.enabled = !mute;
    }
  }

  Future<void> endCall() async {
    for (final pc in _peerConnections.values) {
      await pc.close();
    }
    _peerConnections.clear();
    _peerUsers.clear();
    _remoteStreams.clear();

    for (final track in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
      track.stop();
    }
    _localStream = null;
    _speakerEnabled = false;

    try {
      await Helper.setSpeakerphoneOn(false);
      await Helper.clearAndroidCommunicationDevice();
    } catch (_) {
      // Safe best-effort cleanup.
    }

    _remoteStreamController.add({});
  }

  Future<void> dispose() async {
    _signalingSubscription?.cancel();
    await endCall();
    _remoteStreamController.close();
  }
}
