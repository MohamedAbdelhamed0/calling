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
    final mediaConstraints = {
      'audio': true,
      'video': false,
    };
    _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
  }

  Future<void> callUsers(List<UserModel> users, String localUserId) async {
    await startLocalAudio();

    for (final user in users) {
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
      });
    }
  }

  Future<RTCPeerConnection> _createPeerConnection(String peerId) async {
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
      }
    };

    return pc;
  }

  void _handleSignalingMessage(Map<String, dynamic> message) async {
    final type = message['type'] as String?;
    final fromId = message['fromId'] as String?;
    if (type == null || fromId == null) {
      return;
    }

    switch (type) {
      case 'offer':
        await _handleOffer(fromId, message);
        break;
      case 'answer':
        await _handleAnswer(fromId, message);
        break;
      case 'ice_candidate':
        await _handleIceCandidate(fromId, message);
        break;
      case 'call_end':
        await _handleCallEnd(fromId);
        break;
    }
  }

  Future<void> _handleOffer(String fromId, Map<String, dynamic> message) async {
    await startLocalAudio();
    _peerUsers.putIfAbsent(
      fromId,
      () => UserModel(
        id: fromId,
        name: message['callerName'] as String? ?? 'Unknown',
        ipAddress: '',
        port: SignalingService.signalingPort,
      ),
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
      },
    );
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
    _remoteStreamController.add({});
  }

  void dispose() {
    _signalingSubscription?.cancel();
    endCall();
    _remoteStreamController.close();
  }
}
