import 'package:freezed_annotation/freezed_annotation.dart';

import 'user_model.dart';

part 'call_model.freezed.dart';

enum CallStatus { idle, ringing, connecting, connected, ended }

@freezed
abstract class CallState with _$CallState {
  const factory CallState({
    @Default(CallStatus.idle) CallStatus status,
    @Default(<UserModel>[]) List<UserModel> participants,
    @Default(false) bool isMuted,
    @Default(false) bool isSpeakerOn,
    @Default(Duration.zero) Duration duration,
    String? callId,
  }) = _CallState;
}
