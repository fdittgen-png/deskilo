// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'closure_day.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ClosureDay {

 String get id; String get workspaceId; DateTime get day; String get reason;/// #5119 — the open-data source this day was imported from; null = the
/// workspace's own day.
 String? get source;/// The year and the region (ISO 3166-2; null = nationwide) the import
/// was for.
 int? get sourceYear; String? get sourceRegion;/// The last import that found this day in the source.
 DateTime? get refreshedAt;/// #992 — the server's stamp on this row.
 SystemColumns get system;
/// Create a copy of ClosureDay
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ClosureDayCopyWith<ClosureDay> get copyWith => _$ClosureDayCopyWithImpl<ClosureDay>(this as ClosureDay, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ClosureDay;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ClosureDay&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.workspaceId, _this.workspaceId) || other.workspaceId == _this.workspaceId)&&(identical(other.day, _this.day) || other.day == _this.day)&&(identical(other.reason, _this.reason) || other.reason == _this.reason)&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.sourceYear, _this.sourceYear) || other.sourceYear == _this.sourceYear)&&(identical(other.sourceRegion, _this.sourceRegion) || other.sourceRegion == _this.sourceRegion)&&(identical(other.refreshedAt, _this.refreshedAt) || other.refreshedAt == _this.refreshedAt)&&(identical(other.system, _this.system) || other.system == _this.system));
}


@override
int get hashCode {
  final _this = this as ClosureDay;
  return Object.hash(runtimeType,_this.id,_this.workspaceId,_this.day,_this.reason,_this.source,_this.sourceYear,_this.sourceRegion,_this.refreshedAt,_this.system);
}

@override
String toString() {
  final _this = this as ClosureDay;
  return 'ClosureDay(id: ${_this.id}, workspaceId: ${_this.workspaceId}, day: ${_this.day}, reason: ${_this.reason}, source: ${_this.source}, sourceYear: ${_this.sourceYear}, sourceRegion: ${_this.sourceRegion}, refreshedAt: ${_this.refreshedAt}, system: ${_this.system})';
}


}

/// @nodoc
abstract mixin class $ClosureDayCopyWith<$Res>  {
  factory $ClosureDayCopyWith(ClosureDay value, $Res Function(ClosureDay) _then) = _$ClosureDayCopyWithImpl;
@useResult
$Res call({
 String id, String workspaceId, DateTime day, String reason, String? source, int? sourceYear, String? sourceRegion, DateTime? refreshedAt, SystemColumns system
});




}
/// @nodoc
class _$ClosureDayCopyWithImpl<$Res>
    implements $ClosureDayCopyWith<$Res> {
  _$ClosureDayCopyWithImpl(this._self, this._then);

  final ClosureDay _self;
  final $Res Function(ClosureDay) _then;

/// Create a copy of ClosureDay
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? workspaceId = null,Object? day = null,Object? reason = null,Object? source = freezed,Object? sourceYear = freezed,Object? sourceRegion = freezed,Object? refreshedAt = freezed,Object? system = null,}) {
  return _then(ClosureDay(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,workspaceId: null == workspaceId ? _self.workspaceId : workspaceId // ignore: cast_nullable_to_non_nullable
as String,day: null == day ? _self.day : day // ignore: cast_nullable_to_non_nullable
as DateTime,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,source: freezed == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String?,sourceYear: freezed == sourceYear ? _self.sourceYear : sourceYear // ignore: cast_nullable_to_non_nullable
as int?,sourceRegion: freezed == sourceRegion ? _self.sourceRegion : sourceRegion // ignore: cast_nullable_to_non_nullable
as String?,refreshedAt: freezed == refreshedAt ? _self.refreshedAt : refreshedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}

}


/// Adds pattern-matching-related methods to [ClosureDay].
extension ClosureDayPatterns on ClosureDay {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ClosureDay value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ClosureDay() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ClosureDay value)  $default,){
final _that = this;
switch (_that) {
case _ClosureDay():
return $default(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ClosureDay value)?  $default,){
final _that = this;
switch (_that) {
case _ClosureDay() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String workspaceId,  DateTime day,  String reason,  String? source,  int? sourceYear,  String? sourceRegion,  DateTime? refreshedAt,  SystemColumns system)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ClosureDay() when $default != null:
return $default(_that.id,_that.workspaceId,_that.day,_that.reason,_that.source,_that.sourceYear,_that.sourceRegion,_that.refreshedAt,_that.system);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String workspaceId,  DateTime day,  String reason,  String? source,  int? sourceYear,  String? sourceRegion,  DateTime? refreshedAt,  SystemColumns system)  $default,) {final _that = this;
switch (_that) {
case _ClosureDay():
return $default(_that.id,_that.workspaceId,_that.day,_that.reason,_that.source,_that.sourceYear,_that.sourceRegion,_that.refreshedAt,_that.system);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String workspaceId,  DateTime day,  String reason,  String? source,  int? sourceYear,  String? sourceRegion,  DateTime? refreshedAt,  SystemColumns system)?  $default,) {final _that = this;
switch (_that) {
case _ClosureDay() when $default != null:
return $default(_that.id,_that.workspaceId,_that.day,_that.reason,_that.source,_that.sourceYear,_that.sourceRegion,_that.refreshedAt,_that.system);case _:
  return null;

}
}

}

/// @nodoc


class _ClosureDay implements ClosureDay {
  const _ClosureDay({required this.id, required this.workspaceId, required this.day, required this.reason, this.source, this.sourceYear, this.sourceRegion, this.refreshedAt, this.system = SystemColumns.none});
  

@override final  String id;
@override final  String workspaceId;
@override final  DateTime day;
@override final  String reason;
/// #5119 — the open-data source this day was imported from; null = the
/// workspace's own day.
@override final  String? source;
/// The year and the region (ISO 3166-2; null = nationwide) the import
/// was for.
@override final  int? sourceYear;
@override final  String? sourceRegion;
/// The last import that found this day in the source.
@override final  DateTime? refreshedAt;
/// #992 — the server's stamp on this row.
@override@JsonKey() final  SystemColumns system;

/// Create a copy of ClosureDay
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ClosureDayCopyWith<_ClosureDay> get copyWith => __$ClosureDayCopyWithImpl<_ClosureDay>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ClosureDay&&(identical(other.id, id) || other.id == id)&&(identical(other.workspaceId, workspaceId) || other.workspaceId == workspaceId)&&(identical(other.day, day) || other.day == day)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.source, source) || other.source == source)&&(identical(other.sourceYear, sourceYear) || other.sourceYear == sourceYear)&&(identical(other.sourceRegion, sourceRegion) || other.sourceRegion == sourceRegion)&&(identical(other.refreshedAt, refreshedAt) || other.refreshedAt == refreshedAt)&&(identical(other.system, system) || other.system == system));
}


@override
int get hashCode {
    return Object.hash(runtimeType,id,workspaceId,day,reason,source,sourceYear,sourceRegion,refreshedAt,system);
}

@override
String toString() {
    return 'ClosureDay(id: $id, workspaceId: $workspaceId, day: $day, reason: $reason, source: $source, sourceYear: $sourceYear, sourceRegion: $sourceRegion, refreshedAt: $refreshedAt, system: $system)';
}


}

/// @nodoc
abstract mixin class _$ClosureDayCopyWith<$Res> implements $ClosureDayCopyWith<$Res> {
  factory _$ClosureDayCopyWith(_ClosureDay value, $Res Function(_ClosureDay) _then) = __$ClosureDayCopyWithImpl;
@override @useResult
$Res call({
 String id, String workspaceId, DateTime day, String reason, String? source, int? sourceYear, String? sourceRegion, DateTime? refreshedAt, SystemColumns system
});




}
/// @nodoc
class __$ClosureDayCopyWithImpl<$Res>
    implements _$ClosureDayCopyWith<$Res> {
  __$ClosureDayCopyWithImpl(this._self, this._then);

  final _ClosureDay _self;
  final $Res Function(_ClosureDay) _then;

/// Create a copy of ClosureDay
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? workspaceId = null,Object? day = null,Object? reason = null,Object? source = freezed,Object? sourceYear = freezed,Object? sourceRegion = freezed,Object? refreshedAt = freezed,Object? system = null,}) {
  return _then(_ClosureDay(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,workspaceId: null == workspaceId ? _self.workspaceId : workspaceId // ignore: cast_nullable_to_non_nullable
as String,day: null == day ? _self.day : day // ignore: cast_nullable_to_non_nullable
as DateTime,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,source: freezed == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String?,sourceYear: freezed == sourceYear ? _self.sourceYear : sourceYear // ignore: cast_nullable_to_non_nullable
as int?,sourceRegion: freezed == sourceRegion ? _self.sourceRegion : sourceRegion // ignore: cast_nullable_to_non_nullable
as String?,refreshedAt: freezed == refreshedAt ? _self.refreshedAt : refreshedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}


}

// dart format on
