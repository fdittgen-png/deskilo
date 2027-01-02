// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'ledger_entry.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$LedgerEntry {

 String get id; String get memberId; LedgerKind get kind; LedgerCategory get category; int get amountCents; String get description; String get period;/// When the entry was BOOKED — the audit stamp, never editable.
 DateTime get createdAt;/// When the money actually moved (0070). A transfer made on the 3rd
/// and recorded on the 26th is dated the 3rd; null on entries booked
/// before 0070 and on those where booking IS the event.
 DateTime? get occurredOn;/// #4165 (0901) — how the entry is spent: `legacy` by the month rules,
/// `explicit` only by the allocations that name it (a payment of invoices
/// without a month, posted in the month it arrived).
 String get allocationMode;/// The number of the invoice of its own that bills this charge, such as a
/// rental invoiced for itself: the month then does not count it. Null for
/// every charge that is on none.
 String? get ownInvoiceNumber;/// What the description says, as facts: a kind and its values. The reader's language words them; [description] is
/// the stored text for whoever cannot read them. Null for a text somebody wrote.
 Map<String, Object?>? get textFacts;/// #992 — the server's stamp on this row.
 SystemColumns get system;
/// Create a copy of LedgerEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LedgerEntryCopyWith<LedgerEntry> get copyWith => _$LedgerEntryCopyWithImpl<LedgerEntry>(this as LedgerEntry, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as LedgerEntry;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LedgerEntry&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.memberId, _this.memberId) || other.memberId == _this.memberId)&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.amountCents, _this.amountCents) || other.amountCents == _this.amountCents)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.period, _this.period) || other.period == _this.period)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.occurredOn, _this.occurredOn) || other.occurredOn == _this.occurredOn)&&(identical(other.allocationMode, _this.allocationMode) || other.allocationMode == _this.allocationMode)&&(identical(other.ownInvoiceNumber, _this.ownInvoiceNumber) || other.ownInvoiceNumber == _this.ownInvoiceNumber)&&const DeepCollectionEquality().equals(other.textFacts, _this.textFacts)&&(identical(other.system, _this.system) || other.system == _this.system));
}


@override
int get hashCode {
  final _this = this as LedgerEntry;
  return Object.hash(runtimeType,_this.id,_this.memberId,_this.kind,_this.category,_this.amountCents,_this.description,_this.period,_this.createdAt,_this.occurredOn,_this.allocationMode,_this.ownInvoiceNumber,const DeepCollectionEquality().hash(_this.textFacts),_this.system);
}

@override
String toString() {
  final _this = this as LedgerEntry;
  return 'LedgerEntry(id: ${_this.id}, memberId: ${_this.memberId}, kind: ${_this.kind}, category: ${_this.category}, amountCents: ${_this.amountCents}, description: ${_this.description}, period: ${_this.period}, createdAt: ${_this.createdAt}, occurredOn: ${_this.occurredOn}, allocationMode: ${_this.allocationMode}, ownInvoiceNumber: ${_this.ownInvoiceNumber}, textFacts: ${_this.textFacts}, system: ${_this.system})';
}


}

/// @nodoc
abstract mixin class $LedgerEntryCopyWith<$Res>  {
  factory $LedgerEntryCopyWith(LedgerEntry value, $Res Function(LedgerEntry) _then) = _$LedgerEntryCopyWithImpl;
@useResult
$Res call({
 String id, String memberId, LedgerKind kind, LedgerCategory category, int amountCents, String description, String period, DateTime createdAt, DateTime? occurredOn, String allocationMode, String? ownInvoiceNumber, Map<String, Object?>? textFacts, SystemColumns system
});




}
/// @nodoc
class _$LedgerEntryCopyWithImpl<$Res>
    implements $LedgerEntryCopyWith<$Res> {
  _$LedgerEntryCopyWithImpl(this._self, this._then);

  final LedgerEntry _self;
  final $Res Function(LedgerEntry) _then;

/// Create a copy of LedgerEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? memberId = null,Object? kind = null,Object? category = null,Object? amountCents = null,Object? description = null,Object? period = null,Object? createdAt = null,Object? occurredOn = freezed,Object? allocationMode = null,Object? ownInvoiceNumber = freezed,Object? textFacts = freezed,Object? system = null,}) {
  return _then(LedgerEntry(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,memberId: null == memberId ? _self.memberId : memberId // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as LedgerKind,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as LedgerCategory,amountCents: null == amountCents ? _self.amountCents : amountCents // ignore: cast_nullable_to_non_nullable
as int,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,period: null == period ? _self.period : period // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,occurredOn: freezed == occurredOn ? _self.occurredOn : occurredOn // ignore: cast_nullable_to_non_nullable
as DateTime?,allocationMode: null == allocationMode ? _self.allocationMode : allocationMode // ignore: cast_nullable_to_non_nullable
as String,ownInvoiceNumber: freezed == ownInvoiceNumber ? _self.ownInvoiceNumber : ownInvoiceNumber // ignore: cast_nullable_to_non_nullable
as String?,textFacts: freezed == textFacts ? _self.textFacts : textFacts // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>?,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}

}


/// Adds pattern-matching-related methods to [LedgerEntry].
extension LedgerEntryPatterns on LedgerEntry {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _LedgerEntry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _LedgerEntry() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _LedgerEntry value)  $default,){
final _that = this;
switch (_that) {
case _LedgerEntry():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _LedgerEntry value)?  $default,){
final _that = this;
switch (_that) {
case _LedgerEntry() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String memberId,  LedgerKind kind,  LedgerCategory category,  int amountCents,  String description,  String period,  DateTime createdAt,  DateTime? occurredOn,  String allocationMode,  String? ownInvoiceNumber,  Map<String, Object?>? textFacts,  SystemColumns system)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _LedgerEntry() when $default != null:
return $default(_that.id,_that.memberId,_that.kind,_that.category,_that.amountCents,_that.description,_that.period,_that.createdAt,_that.occurredOn,_that.allocationMode,_that.ownInvoiceNumber,_that.textFacts,_that.system);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String memberId,  LedgerKind kind,  LedgerCategory category,  int amountCents,  String description,  String period,  DateTime createdAt,  DateTime? occurredOn,  String allocationMode,  String? ownInvoiceNumber,  Map<String, Object?>? textFacts,  SystemColumns system)  $default,) {final _that = this;
switch (_that) {
case _LedgerEntry():
return $default(_that.id,_that.memberId,_that.kind,_that.category,_that.amountCents,_that.description,_that.period,_that.createdAt,_that.occurredOn,_that.allocationMode,_that.ownInvoiceNumber,_that.textFacts,_that.system);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String memberId,  LedgerKind kind,  LedgerCategory category,  int amountCents,  String description,  String period,  DateTime createdAt,  DateTime? occurredOn,  String allocationMode,  String? ownInvoiceNumber,  Map<String, Object?>? textFacts,  SystemColumns system)?  $default,) {final _that = this;
switch (_that) {
case _LedgerEntry() when $default != null:
return $default(_that.id,_that.memberId,_that.kind,_that.category,_that.amountCents,_that.description,_that.period,_that.createdAt,_that.occurredOn,_that.allocationMode,_that.ownInvoiceNumber,_that.textFacts,_that.system);case _:
  return null;

}
}

}

/// @nodoc


class _LedgerEntry extends LedgerEntry {
  const _LedgerEntry({required this.id, required this.memberId, required this.kind, required this.category, required this.amountCents, required this.description, required this.period, required this.createdAt, this.occurredOn, this.allocationMode = 'legacy', this.ownInvoiceNumber,  Map<String, Object?>? textFacts, this.system = SystemColumns.none}): _textFacts = textFacts,super._();
  

@override final  String id;
@override final  String memberId;
@override final  LedgerKind kind;
@override final  LedgerCategory category;
@override final  int amountCents;
@override final  String description;
@override final  String period;
/// When the entry was BOOKED — the audit stamp, never editable.
@override final  DateTime createdAt;
/// When the money actually moved (0070). A transfer made on the 3rd
/// and recorded on the 26th is dated the 3rd; null on entries booked
/// before 0070 and on those where booking IS the event.
@override final  DateTime? occurredOn;
/// #4165 (0901) — how the entry is spent: `legacy` by the month rules,
/// `explicit` only by the allocations that name it (a payment of invoices
/// without a month, posted in the month it arrived).
@override@JsonKey() final  String allocationMode;
/// The number of the invoice of its own that bills this charge, such as a
/// rental invoiced for itself: the month then does not count it. Null for
/// every charge that is on none.
@override final  String? ownInvoiceNumber;
/// What the description says, as facts: a kind and its values. The reader's language words them; [description] is
/// the stored text for whoever cannot read them. Null for a text somebody wrote.
 final  Map<String, Object?>? _textFacts;
/// What the description says, as facts: a kind and its values. The reader's language words them; [description] is
/// the stored text for whoever cannot read them. Null for a text somebody wrote.
@override Map<String, Object?>? get textFacts {
  final value = _textFacts;
  if (value == null) return null;
  if (_textFacts is EqualUnmodifiableMapView) return _textFacts;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

/// #992 — the server's stamp on this row.
@override@JsonKey() final  SystemColumns system;

/// Create a copy of LedgerEntry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$LedgerEntryCopyWith<_LedgerEntry> get copyWith => __$LedgerEntryCopyWithImpl<_LedgerEntry>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _LedgerEntry&&(identical(other.id, id) || other.id == id)&&(identical(other.memberId, memberId) || other.memberId == memberId)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.category, category) || other.category == category)&&(identical(other.amountCents, amountCents) || other.amountCents == amountCents)&&(identical(other.description, description) || other.description == description)&&(identical(other.period, period) || other.period == period)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.occurredOn, occurredOn) || other.occurredOn == occurredOn)&&(identical(other.allocationMode, allocationMode) || other.allocationMode == allocationMode)&&(identical(other.ownInvoiceNumber, ownInvoiceNumber) || other.ownInvoiceNumber == ownInvoiceNumber)&&const DeepCollectionEquality().equals(other.textFacts, _textFacts)&&(identical(other.system, system) || other.system == system));
}


@override
int get hashCode {
    return Object.hash(runtimeType,id,memberId,kind,category,amountCents,description,period,createdAt,occurredOn,allocationMode,ownInvoiceNumber,const DeepCollectionEquality().hash(_textFacts),system);
}

@override
String toString() {
    return 'LedgerEntry(id: $id, memberId: $memberId, kind: $kind, category: $category, amountCents: $amountCents, description: $description, period: $period, createdAt: $createdAt, occurredOn: $occurredOn, allocationMode: $allocationMode, ownInvoiceNumber: $ownInvoiceNumber, textFacts: $textFacts, system: $system)';
}


}

/// @nodoc
abstract mixin class _$LedgerEntryCopyWith<$Res> implements $LedgerEntryCopyWith<$Res> {
  factory _$LedgerEntryCopyWith(_LedgerEntry value, $Res Function(_LedgerEntry) _then) = __$LedgerEntryCopyWithImpl;
@override @useResult
$Res call({
 String id, String memberId, LedgerKind kind, LedgerCategory category, int amountCents, String description, String period, DateTime createdAt, DateTime? occurredOn, String allocationMode, String? ownInvoiceNumber, Map<String, Object?>? textFacts, SystemColumns system
});




}
/// @nodoc
class __$LedgerEntryCopyWithImpl<$Res>
    implements _$LedgerEntryCopyWith<$Res> {
  __$LedgerEntryCopyWithImpl(this._self, this._then);

  final _LedgerEntry _self;
  final $Res Function(_LedgerEntry) _then;

/// Create a copy of LedgerEntry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? memberId = null,Object? kind = null,Object? category = null,Object? amountCents = null,Object? description = null,Object? period = null,Object? createdAt = null,Object? occurredOn = freezed,Object? allocationMode = null,Object? ownInvoiceNumber = freezed,Object? textFacts = freezed,Object? system = null,}) {
  return _then(_LedgerEntry(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,memberId: null == memberId ? _self.memberId : memberId // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as LedgerKind,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as LedgerCategory,amountCents: null == amountCents ? _self.amountCents : amountCents // ignore: cast_nullable_to_non_nullable
as int,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,period: null == period ? _self.period : period // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,occurredOn: freezed == occurredOn ? _self.occurredOn : occurredOn // ignore: cast_nullable_to_non_nullable
as DateTime?,allocationMode: null == allocationMode ? _self.allocationMode : allocationMode // ignore: cast_nullable_to_non_nullable
as String,ownInvoiceNumber: freezed == ownInvoiceNumber ? _self.ownInvoiceNumber : ownInvoiceNumber // ignore: cast_nullable_to_non_nullable
as String?,textFacts: freezed == textFacts ? _self._textFacts : textFacts // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>?,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}


}

// dart format on
