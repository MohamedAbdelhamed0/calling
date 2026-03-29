// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'call_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$CallState {
  CallStatus get status;
  List<UserModel> get participants;
  bool get isMuted;
  bool get isSpeakerOn;
  Duration get duration;
  String? get callId;

  /// Create a copy of CallState
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CallStateCopyWith<CallState> get copyWith =>
      _$CallStateCopyWithImpl<CallState>(this as CallState, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CallState &&
            (identical(other.status, status) || other.status == status) &&
            const DeepCollectionEquality()
                .equals(other.participants, participants) &&
            (identical(other.isMuted, isMuted) || other.isMuted == isMuted) &&
            (identical(other.isSpeakerOn, isSpeakerOn) ||
                other.isSpeakerOn == isSpeakerOn) &&
            (identical(other.duration, duration) ||
                other.duration == duration) &&
            (identical(other.callId, callId) || other.callId == callId));
  }

  @override
  int get hashCode => Object.hash(
      runtimeType,
      status,
      const DeepCollectionEquality().hash(participants),
      isMuted,
      isSpeakerOn,
      duration,
      callId);

  @override
  String toString() {
    return 'CallState(status: $status, participants: $participants, isMuted: $isMuted, isSpeakerOn: $isSpeakerOn, duration: $duration, callId: $callId)';
  }
}

/// @nodoc
abstract mixin class $CallStateCopyWith<$Res> {
  factory $CallStateCopyWith(CallState value, $Res Function(CallState) _then) =
      _$CallStateCopyWithImpl;
  @useResult
  $Res call(
      {CallStatus status,
      List<UserModel> participants,
      bool isMuted,
      bool isSpeakerOn,
      Duration duration,
      String? callId});
}

/// @nodoc
class _$CallStateCopyWithImpl<$Res> implements $CallStateCopyWith<$Res> {
  _$CallStateCopyWithImpl(this._self, this._then);

  final CallState _self;
  final $Res Function(CallState) _then;

  /// Create a copy of CallState
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? status = null,
    Object? participants = null,
    Object? isMuted = null,
    Object? isSpeakerOn = null,
    Object? duration = null,
    Object? callId = freezed,
  }) {
    return _then(_self.copyWith(
      status: null == status
          ? _self.status
          : status // ignore: cast_nullable_to_non_nullable
              as CallStatus,
      participants: null == participants
          ? _self.participants
          : participants // ignore: cast_nullable_to_non_nullable
              as List<UserModel>,
      isMuted: null == isMuted
          ? _self.isMuted
          : isMuted // ignore: cast_nullable_to_non_nullable
              as bool,
      isSpeakerOn: null == isSpeakerOn
          ? _self.isSpeakerOn
          : isSpeakerOn // ignore: cast_nullable_to_non_nullable
              as bool,
      duration: null == duration
          ? _self.duration
          : duration // ignore: cast_nullable_to_non_nullable
              as Duration,
      callId: freezed == callId
          ? _self.callId
          : callId // ignore: cast_nullable_to_non_nullable
              as String?,
    ));
  }
}

/// Adds pattern-matching-related methods to [CallState].
extension CallStatePatterns on CallState {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_CallState value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CallState() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(
    TResult Function(_CallState value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CallState():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(
    TResult? Function(_CallState value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CallState() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(CallStatus status, List<UserModel> participants,
            bool isMuted, bool isSpeakerOn, Duration duration, String? callId)?
        $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CallState() when $default != null:
        return $default(_that.status, _that.participants, _that.isMuted,
            _that.isSpeakerOn, _that.duration, _that.callId);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(CallStatus status, List<UserModel> participants,
            bool isMuted, bool isSpeakerOn, Duration duration, String? callId)
        $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CallState():
        return $default(_that.status, _that.participants, _that.isMuted,
            _that.isSpeakerOn, _that.duration, _that.callId);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(CallStatus status, List<UserModel> participants,
            bool isMuted, bool isSpeakerOn, Duration duration, String? callId)?
        $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CallState() when $default != null:
        return $default(_that.status, _that.participants, _that.isMuted,
            _that.isSpeakerOn, _that.duration, _that.callId);
      case _:
        return null;
    }
  }
}

/// @nodoc

class _CallState implements CallState {
  const _CallState(
      {this.status = CallStatus.idle,
      final List<UserModel> participants = const <UserModel>[],
      this.isMuted = false,
      this.isSpeakerOn = false,
      this.duration = Duration.zero,
      this.callId})
      : _participants = participants;

  @override
  @JsonKey()
  final CallStatus status;
  final List<UserModel> _participants;
  @override
  @JsonKey()
  List<UserModel> get participants {
    if (_participants is EqualUnmodifiableListView) return _participants;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_participants);
  }

  @override
  @JsonKey()
  final bool isMuted;
  @override
  @JsonKey()
  final bool isSpeakerOn;
  @override
  @JsonKey()
  final Duration duration;
  @override
  final String? callId;

  /// Create a copy of CallState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CallStateCopyWith<_CallState> get copyWith =>
      __$CallStateCopyWithImpl<_CallState>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CallState &&
            (identical(other.status, status) || other.status == status) &&
            const DeepCollectionEquality()
                .equals(other._participants, _participants) &&
            (identical(other.isMuted, isMuted) || other.isMuted == isMuted) &&
            (identical(other.isSpeakerOn, isSpeakerOn) ||
                other.isSpeakerOn == isSpeakerOn) &&
            (identical(other.duration, duration) ||
                other.duration == duration) &&
            (identical(other.callId, callId) || other.callId == callId));
  }

  @override
  int get hashCode => Object.hash(
      runtimeType,
      status,
      const DeepCollectionEquality().hash(_participants),
      isMuted,
      isSpeakerOn,
      duration,
      callId);

  @override
  String toString() {
    return 'CallState(status: $status, participants: $participants, isMuted: $isMuted, isSpeakerOn: $isSpeakerOn, duration: $duration, callId: $callId)';
  }
}

/// @nodoc
abstract mixin class _$CallStateCopyWith<$Res>
    implements $CallStateCopyWith<$Res> {
  factory _$CallStateCopyWith(
          _CallState value, $Res Function(_CallState) _then) =
      __$CallStateCopyWithImpl;
  @override
  @useResult
  $Res call(
      {CallStatus status,
      List<UserModel> participants,
      bool isMuted,
      bool isSpeakerOn,
      Duration duration,
      String? callId});
}

/// @nodoc
class __$CallStateCopyWithImpl<$Res> implements _$CallStateCopyWith<$Res> {
  __$CallStateCopyWithImpl(this._self, this._then);

  final _CallState _self;
  final $Res Function(_CallState) _then;

  /// Create a copy of CallState
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? status = null,
    Object? participants = null,
    Object? isMuted = null,
    Object? isSpeakerOn = null,
    Object? duration = null,
    Object? callId = freezed,
  }) {
    return _then(_CallState(
      status: null == status
          ? _self.status
          : status // ignore: cast_nullable_to_non_nullable
              as CallStatus,
      participants: null == participants
          ? _self._participants
          : participants // ignore: cast_nullable_to_non_nullable
              as List<UserModel>,
      isMuted: null == isMuted
          ? _self.isMuted
          : isMuted // ignore: cast_nullable_to_non_nullable
              as bool,
      isSpeakerOn: null == isSpeakerOn
          ? _self.isSpeakerOn
          : isSpeakerOn // ignore: cast_nullable_to_non_nullable
              as bool,
      duration: null == duration
          ? _self.duration
          : duration // ignore: cast_nullable_to_non_nullable
              as Duration,
      callId: freezed == callId
          ? _self.callId
          : callId // ignore: cast_nullable_to_non_nullable
              as String?,
    ));
  }
}

// dart format on
