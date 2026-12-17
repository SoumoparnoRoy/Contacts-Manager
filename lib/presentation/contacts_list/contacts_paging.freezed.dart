// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'contacts_paging.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ContactsPaging {

 int get nextSkip; bool get hasMore; bool get isLoading; Failure? get failure;
/// Create a copy of ContactsPaging
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ContactsPagingCopyWith<ContactsPaging> get copyWith => _$ContactsPagingCopyWithImpl<ContactsPaging>(this as ContactsPaging, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ContactsPaging;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ContactsPaging&&(identical(other.nextSkip, _this.nextSkip) || other.nextSkip == _this.nextSkip)&&(identical(other.hasMore, _this.hasMore) || other.hasMore == _this.hasMore)&&(identical(other.isLoading, _this.isLoading) || other.isLoading == _this.isLoading)&&(identical(other.failure, _this.failure) || other.failure == _this.failure));
}


@override
int get hashCode {
  final _this = this as ContactsPaging;
  return Object.hash(runtimeType,_this.nextSkip,_this.hasMore,_this.isLoading,_this.failure);
}

@override
String toString() {
  final _this = this as ContactsPaging;
  return 'ContactsPaging(nextSkip: ${_this.nextSkip}, hasMore: ${_this.hasMore}, isLoading: ${_this.isLoading}, failure: ${_this.failure})';
}


}

/// @nodoc
abstract mixin class $ContactsPagingCopyWith<$Res>  {
  factory $ContactsPagingCopyWith(ContactsPaging value, $Res Function(ContactsPaging) _then) = _$ContactsPagingCopyWithImpl;
@useResult
$Res call({
 int nextSkip, bool hasMore, bool isLoading, Failure? failure
});




}
/// @nodoc
class _$ContactsPagingCopyWithImpl<$Res>
    implements $ContactsPagingCopyWith<$Res> {
  _$ContactsPagingCopyWithImpl(this._self, this._then);

  final ContactsPaging _self;
  final $Res Function(ContactsPaging) _then;

/// Create a copy of ContactsPaging
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? nextSkip = null,Object? hasMore = null,Object? isLoading = null,Object? failure = freezed,}) {
  return _then(ContactsPaging(
nextSkip: null == nextSkip ? _self.nextSkip : nextSkip // ignore: cast_nullable_to_non_nullable
as int,hasMore: null == hasMore ? _self.hasMore : hasMore // ignore: cast_nullable_to_non_nullable
as bool,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,failure: freezed == failure ? _self.failure : failure // ignore: cast_nullable_to_non_nullable
as Failure?,
  ));
}

}


/// Adds pattern-matching-related methods to [ContactsPaging].
extension ContactsPagingPatterns on ContactsPaging {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ContactsPaging value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ContactsPaging() when $default != null:
return $default(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ContactsPaging value)  $default,){
final _that = this;
switch (_that) {
case _ContactsPaging():
return $default(_that);case _:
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ContactsPaging value)?  $default,){
final _that = this;
switch (_that) {
case _ContactsPaging() when $default != null:
return $default(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int nextSkip,  bool hasMore,  bool isLoading,  Failure? failure)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ContactsPaging() when $default != null:
return $default(_that.nextSkip,_that.hasMore,_that.isLoading,_that.failure);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int nextSkip,  bool hasMore,  bool isLoading,  Failure? failure)  $default,) {final _that = this;
switch (_that) {
case _ContactsPaging():
return $default(_that.nextSkip,_that.hasMore,_that.isLoading,_that.failure);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int nextSkip,  bool hasMore,  bool isLoading,  Failure? failure)?  $default,) {final _that = this;
switch (_that) {
case _ContactsPaging() when $default != null:
return $default(_that.nextSkip,_that.hasMore,_that.isLoading,_that.failure);case _:
  return null;

}
}

}

/// @nodoc


class _ContactsPaging extends ContactsPaging {
  const _ContactsPaging({this.nextSkip = 0, this.hasMore = true, this.isLoading = false, this.failure}): super._();
  

@override@JsonKey() final  int nextSkip;
@override@JsonKey() final  bool hasMore;
@override@JsonKey() final  bool isLoading;
@override final  Failure? failure;

/// Create a copy of ContactsPaging
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ContactsPagingCopyWith<_ContactsPaging> get copyWith => __$ContactsPagingCopyWithImpl<_ContactsPaging>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ContactsPaging&&(identical(other.nextSkip, nextSkip) || other.nextSkip == nextSkip)&&(identical(other.hasMore, hasMore) || other.hasMore == hasMore)&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.failure, failure) || other.failure == failure));
}


@override
int get hashCode {
    return Object.hash(runtimeType,nextSkip,hasMore,isLoading,failure);
}

@override
String toString() {
    return 'ContactsPaging(nextSkip: $nextSkip, hasMore: $hasMore, isLoading: $isLoading, failure: $failure)';
}


}

/// @nodoc
abstract mixin class _$ContactsPagingCopyWith<$Res> implements $ContactsPagingCopyWith<$Res> {
  factory _$ContactsPagingCopyWith(_ContactsPaging value, $Res Function(_ContactsPaging) _then) = __$ContactsPagingCopyWithImpl;
@override @useResult
$Res call({
 int nextSkip, bool hasMore, bool isLoading, Failure? failure
});




}
/// @nodoc
class __$ContactsPagingCopyWithImpl<$Res>
    implements _$ContactsPagingCopyWith<$Res> {
  __$ContactsPagingCopyWithImpl(this._self, this._then);

  final _ContactsPaging _self;
  final $Res Function(_ContactsPaging) _then;

/// Create a copy of ContactsPaging
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? nextSkip = null,Object? hasMore = null,Object? isLoading = null,Object? failure = freezed,}) {
  return _then(_ContactsPaging(
nextSkip: null == nextSkip ? _self.nextSkip : nextSkip // ignore: cast_nullable_to_non_nullable
as int,hasMore: null == hasMore ? _self.hasMore : hasMore // ignore: cast_nullable_to_non_nullable
as bool,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,failure: freezed == failure ? _self.failure : failure // ignore: cast_nullable_to_non_nullable
as Failure?,
  ));
}


}

// dart format on
