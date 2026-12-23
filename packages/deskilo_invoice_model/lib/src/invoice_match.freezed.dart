// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'invoice_match.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$InvoiceMatch {

 String get invoiceId; int get paidCents; String get resolution; String get note; String get status; String? get paymentLedgerId; DateTime get matchedAt; String get byName;/// #504 — when the outstanding remainder of an under-paid match was
/// written off through the validation framework. Null = the
/// invoice is STILL OPEN and owed.
 DateTime? get writeoffAt;/// #841 — the event that had to be validated before this match
/// stood. Null on matches recorded before the column was read, and
/// on the ones no rule ever governed.
 String? get eventId;/// #2380 — the value date of the reconciled bank statement line that
/// became the one payment this invoice consumed (0641): the day the
/// money moved at the bank, beside [matchedAt], which still dates the
/// booking. Null when no line, or more than one, explains the payment,
/// and on every match not read from the accounting source.
 DateTime? get valueDate;/// #2380 — that line's reference, null when it has none.
 String? get bankReference;/// What of [paidCents] came from a credit note that was kept as credit:
/// the invoice is paid, and no money arrived for it. Told by the
/// accounting source, zero on every other match.
 int get keptCreditCents;/// What was still due when the rest was given up, credit notes counted.
/// Null while nothing was, and on a write-off that kept no amount.
 int? get writeoffCents;/// The parts in which a credit note was paid back, the first day first.
/// Empty where only their sum is known.
 List<CreditNoteRefund> get refunds;/// The receipts of the books behind this match, told by the accounting
/// source. Null: one plain payment, as the match says. Empty: nothing it
/// was paid with is money received.
 List<InvoiceReceipt>? get receipts;
/// Create a copy of InvoiceMatch
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InvoiceMatchCopyWith<InvoiceMatch> get copyWith => _$InvoiceMatchCopyWithImpl<InvoiceMatch>(this as InvoiceMatch, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as InvoiceMatch;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InvoiceMatch&&(identical(other.invoiceId, _this.invoiceId) || other.invoiceId == _this.invoiceId)&&(identical(other.paidCents, _this.paidCents) || other.paidCents == _this.paidCents)&&(identical(other.resolution, _this.resolution) || other.resolution == _this.resolution)&&(identical(other.note, _this.note) || other.note == _this.note)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.paymentLedgerId, _this.paymentLedgerId) || other.paymentLedgerId == _this.paymentLedgerId)&&(identical(other.matchedAt, _this.matchedAt) || other.matchedAt == _this.matchedAt)&&(identical(other.byName, _this.byName) || other.byName == _this.byName)&&(identical(other.writeoffAt, _this.writeoffAt) || other.writeoffAt == _this.writeoffAt)&&(identical(other.eventId, _this.eventId) || other.eventId == _this.eventId)&&(identical(other.valueDate, _this.valueDate) || other.valueDate == _this.valueDate)&&(identical(other.bankReference, _this.bankReference) || other.bankReference == _this.bankReference)&&(identical(other.keptCreditCents, _this.keptCreditCents) || other.keptCreditCents == _this.keptCreditCents)&&(identical(other.writeoffCents, _this.writeoffCents) || other.writeoffCents == _this.writeoffCents)&&const DeepCollectionEquality().equals(other.refunds, _this.refunds)&&const DeepCollectionEquality().equals(other.receipts, _this.receipts));
}


@override
int get hashCode {
  final _this = this as InvoiceMatch;
  return Object.hash(runtimeType,_this.invoiceId,_this.paidCents,_this.resolution,_this.note,_this.status,_this.paymentLedgerId,_this.matchedAt,_this.byName,_this.writeoffAt,_this.eventId,_this.valueDate,_this.bankReference,_this.keptCreditCents,_this.writeoffCents,const DeepCollectionEquality().hash(_this.refunds),const DeepCollectionEquality().hash(_this.receipts));
}

@override
String toString() {
  final _this = this as InvoiceMatch;
  return 'InvoiceMatch(invoiceId: ${_this.invoiceId}, paidCents: ${_this.paidCents}, resolution: ${_this.resolution}, note: ${_this.note}, status: ${_this.status}, paymentLedgerId: ${_this.paymentLedgerId}, matchedAt: ${_this.matchedAt}, byName: ${_this.byName}, writeoffAt: ${_this.writeoffAt}, eventId: ${_this.eventId}, valueDate: ${_this.valueDate}, bankReference: ${_this.bankReference}, keptCreditCents: ${_this.keptCreditCents}, writeoffCents: ${_this.writeoffCents}, refunds: ${_this.refunds}, receipts: ${_this.receipts})';
}


}

/// @nodoc
abstract mixin class $InvoiceMatchCopyWith<$Res>  {
  factory $InvoiceMatchCopyWith(InvoiceMatch value, $Res Function(InvoiceMatch) _then) = _$InvoiceMatchCopyWithImpl;
@useResult
$Res call({
 String invoiceId, int paidCents, String resolution, String note, String status, String? paymentLedgerId, DateTime matchedAt, String byName, DateTime? writeoffAt, String? eventId, DateTime? valueDate, String? bankReference, int keptCreditCents, int? writeoffCents, List<CreditNoteRefund> refunds, List<InvoiceReceipt>? receipts
});




}
/// @nodoc
class _$InvoiceMatchCopyWithImpl<$Res>
    implements $InvoiceMatchCopyWith<$Res> {
  _$InvoiceMatchCopyWithImpl(this._self, this._then);

  final InvoiceMatch _self;
  final $Res Function(InvoiceMatch) _then;

/// Create a copy of InvoiceMatch
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? invoiceId = null,Object? paidCents = null,Object? resolution = null,Object? note = null,Object? status = null,Object? paymentLedgerId = freezed,Object? matchedAt = null,Object? byName = null,Object? writeoffAt = freezed,Object? eventId = freezed,Object? valueDate = freezed,Object? bankReference = freezed,Object? keptCreditCents = null,Object? writeoffCents = freezed,Object? refunds = null,Object? receipts = freezed,}) {
  return _then(InvoiceMatch(
invoiceId: null == invoiceId ? _self.invoiceId : invoiceId // ignore: cast_nullable_to_non_nullable
as String,paidCents: null == paidCents ? _self.paidCents : paidCents // ignore: cast_nullable_to_non_nullable
as int,resolution: null == resolution ? _self.resolution : resolution // ignore: cast_nullable_to_non_nullable
as String,note: null == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,paymentLedgerId: freezed == paymentLedgerId ? _self.paymentLedgerId : paymentLedgerId // ignore: cast_nullable_to_non_nullable
as String?,matchedAt: null == matchedAt ? _self.matchedAt : matchedAt // ignore: cast_nullable_to_non_nullable
as DateTime,byName: null == byName ? _self.byName : byName // ignore: cast_nullable_to_non_nullable
as String,writeoffAt: freezed == writeoffAt ? _self.writeoffAt : writeoffAt // ignore: cast_nullable_to_non_nullable
as DateTime?,eventId: freezed == eventId ? _self.eventId : eventId // ignore: cast_nullable_to_non_nullable
as String?,valueDate: freezed == valueDate ? _self.valueDate : valueDate // ignore: cast_nullable_to_non_nullable
as DateTime?,bankReference: freezed == bankReference ? _self.bankReference : bankReference // ignore: cast_nullable_to_non_nullable
as String?,keptCreditCents: null == keptCreditCents ? _self.keptCreditCents : keptCreditCents // ignore: cast_nullable_to_non_nullable
as int,writeoffCents: freezed == writeoffCents ? _self.writeoffCents : writeoffCents // ignore: cast_nullable_to_non_nullable
as int?,refunds: null == refunds ? _self.refunds : refunds // ignore: cast_nullable_to_non_nullable
as List<CreditNoteRefund>,receipts: freezed == receipts ? _self.receipts : receipts // ignore: cast_nullable_to_non_nullable
as List<InvoiceReceipt>?,
  ));
}

}


/// Adds pattern-matching-related methods to [InvoiceMatch].
extension InvoiceMatchPatterns on InvoiceMatch {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InvoiceMatch value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InvoiceMatch() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InvoiceMatch value)  $default,){
final _that = this;
switch (_that) {
case _InvoiceMatch():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InvoiceMatch value)?  $default,){
final _that = this;
switch (_that) {
case _InvoiceMatch() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String invoiceId,  int paidCents,  String resolution,  String note,  String status,  String? paymentLedgerId,  DateTime matchedAt,  String byName,  DateTime? writeoffAt,  String? eventId,  DateTime? valueDate,  String? bankReference,  int keptCreditCents,  int? writeoffCents,  List<CreditNoteRefund> refunds,  List<InvoiceReceipt>? receipts)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InvoiceMatch() when $default != null:
return $default(_that.invoiceId,_that.paidCents,_that.resolution,_that.note,_that.status,_that.paymentLedgerId,_that.matchedAt,_that.byName,_that.writeoffAt,_that.eventId,_that.valueDate,_that.bankReference,_that.keptCreditCents,_that.writeoffCents,_that.refunds,_that.receipts);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String invoiceId,  int paidCents,  String resolution,  String note,  String status,  String? paymentLedgerId,  DateTime matchedAt,  String byName,  DateTime? writeoffAt,  String? eventId,  DateTime? valueDate,  String? bankReference,  int keptCreditCents,  int? writeoffCents,  List<CreditNoteRefund> refunds,  List<InvoiceReceipt>? receipts)  $default,) {final _that = this;
switch (_that) {
case _InvoiceMatch():
return $default(_that.invoiceId,_that.paidCents,_that.resolution,_that.note,_that.status,_that.paymentLedgerId,_that.matchedAt,_that.byName,_that.writeoffAt,_that.eventId,_that.valueDate,_that.bankReference,_that.keptCreditCents,_that.writeoffCents,_that.refunds,_that.receipts);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String invoiceId,  int paidCents,  String resolution,  String note,  String status,  String? paymentLedgerId,  DateTime matchedAt,  String byName,  DateTime? writeoffAt,  String? eventId,  DateTime? valueDate,  String? bankReference,  int keptCreditCents,  int? writeoffCents,  List<CreditNoteRefund> refunds,  List<InvoiceReceipt>? receipts)?  $default,) {final _that = this;
switch (_that) {
case _InvoiceMatch() when $default != null:
return $default(_that.invoiceId,_that.paidCents,_that.resolution,_that.note,_that.status,_that.paymentLedgerId,_that.matchedAt,_that.byName,_that.writeoffAt,_that.eventId,_that.valueDate,_that.bankReference,_that.keptCreditCents,_that.writeoffCents,_that.refunds,_that.receipts);case _:
  return null;

}
}

}

/// @nodoc


class _InvoiceMatch extends InvoiceMatch {
  const _InvoiceMatch({required this.invoiceId, required this.paidCents, required this.resolution, this.note = '', this.status = 'confirmed', this.paymentLedgerId, required this.matchedAt, this.byName = '', this.writeoffAt, this.eventId, this.valueDate, this.bankReference, this.keptCreditCents = 0, this.writeoffCents,  List<CreditNoteRefund> refunds = const <CreditNoteRefund>[],  List<InvoiceReceipt>? receipts}): _refunds = refunds,_receipts = receipts,super._();
  

@override final  String invoiceId;
@override final  int paidCents;
@override final  String resolution;
@override@JsonKey() final  String note;
@override@JsonKey() final  String status;
@override final  String? paymentLedgerId;
@override final  DateTime matchedAt;
@override@JsonKey() final  String byName;
/// #504 — when the outstanding remainder of an under-paid match was
/// written off through the validation framework. Null = the
/// invoice is STILL OPEN and owed.
@override final  DateTime? writeoffAt;
/// #841 — the event that had to be validated before this match
/// stood. Null on matches recorded before the column was read, and
/// on the ones no rule ever governed.
@override final  String? eventId;
/// #2380 — the value date of the reconciled bank statement line that
/// became the one payment this invoice consumed (0641): the day the
/// money moved at the bank, beside [matchedAt], which still dates the
/// booking. Null when no line, or more than one, explains the payment,
/// and on every match not read from the accounting source.
@override final  DateTime? valueDate;
/// #2380 — that line's reference, null when it has none.
@override final  String? bankReference;
/// What of [paidCents] came from a credit note that was kept as credit:
/// the invoice is paid, and no money arrived for it. Told by the
/// accounting source, zero on every other match.
@override@JsonKey() final  int keptCreditCents;
/// What was still due when the rest was given up, credit notes counted.
/// Null while nothing was, and on a write-off that kept no amount.
@override final  int? writeoffCents;
/// The parts in which a credit note was paid back, the first day first.
/// Empty where only their sum is known.
 final  List<CreditNoteRefund> _refunds;
/// The parts in which a credit note was paid back, the first day first.
/// Empty where only their sum is known.
@override@JsonKey() List<CreditNoteRefund> get refunds {
  if (_refunds is EqualUnmodifiableListView) return _refunds;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_refunds);
}

/// The receipts of the books behind this match, told by the accounting
/// source. Null: one plain payment, as the match says. Empty: nothing it
/// was paid with is money received.
 final  List<InvoiceReceipt>? _receipts;
/// The receipts of the books behind this match, told by the accounting
/// source. Null: one plain payment, as the match says. Empty: nothing it
/// was paid with is money received.
@override List<InvoiceReceipt>? get receipts {
  final value = _receipts;
  if (value == null) return null;
  if (_receipts is EqualUnmodifiableListView) return _receipts;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}


/// Create a copy of InvoiceMatch
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InvoiceMatchCopyWith<_InvoiceMatch> get copyWith => __$InvoiceMatchCopyWithImpl<_InvoiceMatch>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InvoiceMatch&&(identical(other.invoiceId, invoiceId) || other.invoiceId == invoiceId)&&(identical(other.paidCents, paidCents) || other.paidCents == paidCents)&&(identical(other.resolution, resolution) || other.resolution == resolution)&&(identical(other.note, note) || other.note == note)&&(identical(other.status, status) || other.status == status)&&(identical(other.paymentLedgerId, paymentLedgerId) || other.paymentLedgerId == paymentLedgerId)&&(identical(other.matchedAt, matchedAt) || other.matchedAt == matchedAt)&&(identical(other.byName, byName) || other.byName == byName)&&(identical(other.writeoffAt, writeoffAt) || other.writeoffAt == writeoffAt)&&(identical(other.eventId, eventId) || other.eventId == eventId)&&(identical(other.valueDate, valueDate) || other.valueDate == valueDate)&&(identical(other.bankReference, bankReference) || other.bankReference == bankReference)&&(identical(other.keptCreditCents, keptCreditCents) || other.keptCreditCents == keptCreditCents)&&(identical(other.writeoffCents, writeoffCents) || other.writeoffCents == writeoffCents)&&const DeepCollectionEquality().equals(other.refunds, _refunds)&&const DeepCollectionEquality().equals(other.receipts, _receipts));
}


@override
int get hashCode {
    return Object.hash(runtimeType,invoiceId,paidCents,resolution,note,status,paymentLedgerId,matchedAt,byName,writeoffAt,eventId,valueDate,bankReference,keptCreditCents,writeoffCents,const DeepCollectionEquality().hash(_refunds),const DeepCollectionEquality().hash(_receipts));
}

@override
String toString() {
    return 'InvoiceMatch(invoiceId: $invoiceId, paidCents: $paidCents, resolution: $resolution, note: $note, status: $status, paymentLedgerId: $paymentLedgerId, matchedAt: $matchedAt, byName: $byName, writeoffAt: $writeoffAt, eventId: $eventId, valueDate: $valueDate, bankReference: $bankReference, keptCreditCents: $keptCreditCents, writeoffCents: $writeoffCents, refunds: $refunds, receipts: $receipts)';
}


}

/// @nodoc
abstract mixin class _$InvoiceMatchCopyWith<$Res> implements $InvoiceMatchCopyWith<$Res> {
  factory _$InvoiceMatchCopyWith(_InvoiceMatch value, $Res Function(_InvoiceMatch) _then) = __$InvoiceMatchCopyWithImpl;
@override @useResult
$Res call({
 String invoiceId, int paidCents, String resolution, String note, String status, String? paymentLedgerId, DateTime matchedAt, String byName, DateTime? writeoffAt, String? eventId, DateTime? valueDate, String? bankReference, int keptCreditCents, int? writeoffCents, List<CreditNoteRefund> refunds, List<InvoiceReceipt>? receipts
});




}
/// @nodoc
class __$InvoiceMatchCopyWithImpl<$Res>
    implements _$InvoiceMatchCopyWith<$Res> {
  __$InvoiceMatchCopyWithImpl(this._self, this._then);

  final _InvoiceMatch _self;
  final $Res Function(_InvoiceMatch) _then;

/// Create a copy of InvoiceMatch
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? invoiceId = null,Object? paidCents = null,Object? resolution = null,Object? note = null,Object? status = null,Object? paymentLedgerId = freezed,Object? matchedAt = null,Object? byName = null,Object? writeoffAt = freezed,Object? eventId = freezed,Object? valueDate = freezed,Object? bankReference = freezed,Object? keptCreditCents = null,Object? writeoffCents = freezed,Object? refunds = null,Object? receipts = freezed,}) {
  return _then(_InvoiceMatch(
invoiceId: null == invoiceId ? _self.invoiceId : invoiceId // ignore: cast_nullable_to_non_nullable
as String,paidCents: null == paidCents ? _self.paidCents : paidCents // ignore: cast_nullable_to_non_nullable
as int,resolution: null == resolution ? _self.resolution : resolution // ignore: cast_nullable_to_non_nullable
as String,note: null == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,paymentLedgerId: freezed == paymentLedgerId ? _self.paymentLedgerId : paymentLedgerId // ignore: cast_nullable_to_non_nullable
as String?,matchedAt: null == matchedAt ? _self.matchedAt : matchedAt // ignore: cast_nullable_to_non_nullable
as DateTime,byName: null == byName ? _self.byName : byName // ignore: cast_nullable_to_non_nullable
as String,writeoffAt: freezed == writeoffAt ? _self.writeoffAt : writeoffAt // ignore: cast_nullable_to_non_nullable
as DateTime?,eventId: freezed == eventId ? _self.eventId : eventId // ignore: cast_nullable_to_non_nullable
as String?,valueDate: freezed == valueDate ? _self.valueDate : valueDate // ignore: cast_nullable_to_non_nullable
as DateTime?,bankReference: freezed == bankReference ? _self.bankReference : bankReference // ignore: cast_nullable_to_non_nullable
as String?,keptCreditCents: null == keptCreditCents ? _self.keptCreditCents : keptCreditCents // ignore: cast_nullable_to_non_nullable
as int,writeoffCents: freezed == writeoffCents ? _self.writeoffCents : writeoffCents // ignore: cast_nullable_to_non_nullable
as int?,refunds: null == refunds ? _self._refunds : refunds // ignore: cast_nullable_to_non_nullable
as List<CreditNoteRefund>,receipts: freezed == receipts ? _self._receipts : receipts // ignore: cast_nullable_to_non_nullable
as List<InvoiceReceipt>?,
  ));
}


}

// dart format on
