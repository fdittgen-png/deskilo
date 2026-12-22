// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'invoice.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$InvoiceLine {

 String get kind; String get label; int get quantity; int get amountCents;/// The VAT rate this position was taxed at (0072). Prices are
/// INCLUSIVE, so [amountCents] is the gross and the tax is extracted
/// from it with `vatSplit`. 0 = no VAT (every pre-0072 line, and every
/// credit — money moving is not a supply).
 double get vatPercent;/// #831 — on a settlement, the number of the source invoice this
/// position was carried over from; '' on every other document.
 String get sourceNumber;/// #2356 — the EN 16931 category the server froze on this line (S, Z,
/// E, O, AE, G; 0403); '' on a line issued before it, where readers
/// derive the category from the rate and the regime as they always did.
 String get vatCategory;/// #2362 — a sales-tax line: the price quoted ([amountCents] adds its
/// [taxCents]); null on a VAT document, where [amountCents] is quoted.
 int? get netCents; int get taxCents;/// #3809 — [label] as frozen facts (`{kind, version, values}`), or null.
 Map<String, Object?>? get text;/// #4162 — a `commercial` line's exact facts; read `quantityText`.
 CommercialLine? get commercial;
/// Create a copy of InvoiceLine
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InvoiceLineCopyWith<InvoiceLine> get copyWith => _$InvoiceLineCopyWithImpl<InvoiceLine>(this as InvoiceLine, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as InvoiceLine;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InvoiceLine&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.label, _this.label) || other.label == _this.label)&&(identical(other.quantity, _this.quantity) || other.quantity == _this.quantity)&&(identical(other.amountCents, _this.amountCents) || other.amountCents == _this.amountCents)&&(identical(other.vatPercent, _this.vatPercent) || other.vatPercent == _this.vatPercent)&&(identical(other.sourceNumber, _this.sourceNumber) || other.sourceNumber == _this.sourceNumber)&&(identical(other.vatCategory, _this.vatCategory) || other.vatCategory == _this.vatCategory)&&(identical(other.netCents, _this.netCents) || other.netCents == _this.netCents)&&(identical(other.taxCents, _this.taxCents) || other.taxCents == _this.taxCents)&&const DeepCollectionEquality().equals(other.text, _this.text)&&(identical(other.commercial, _this.commercial) || other.commercial == _this.commercial));
}


@override
int get hashCode {
  final _this = this as InvoiceLine;
  return Object.hash(runtimeType,_this.kind,_this.label,_this.quantity,_this.amountCents,_this.vatPercent,_this.sourceNumber,_this.vatCategory,_this.netCents,_this.taxCents,const DeepCollectionEquality().hash(_this.text),_this.commercial);
}

@override
String toString() {
  final _this = this as InvoiceLine;
  return 'InvoiceLine(kind: ${_this.kind}, label: ${_this.label}, quantity: ${_this.quantity}, amountCents: ${_this.amountCents}, vatPercent: ${_this.vatPercent}, sourceNumber: ${_this.sourceNumber}, vatCategory: ${_this.vatCategory}, netCents: ${_this.netCents}, taxCents: ${_this.taxCents}, text: ${_this.text}, commercial: ${_this.commercial})';
}


}

/// @nodoc
abstract mixin class $InvoiceLineCopyWith<$Res>  {
  factory $InvoiceLineCopyWith(InvoiceLine value, $Res Function(InvoiceLine) _then) = _$InvoiceLineCopyWithImpl;
@useResult
$Res call({
 String kind, String label, int quantity, int amountCents, double vatPercent, String sourceNumber, String vatCategory, int? netCents, int taxCents, Map<String, Object?>? text, CommercialLine? commercial
});




}
/// @nodoc
class _$InvoiceLineCopyWithImpl<$Res>
    implements $InvoiceLineCopyWith<$Res> {
  _$InvoiceLineCopyWithImpl(this._self, this._then);

  final InvoiceLine _self;
  final $Res Function(InvoiceLine) _then;

/// Create a copy of InvoiceLine
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? kind = null,Object? label = null,Object? quantity = null,Object? amountCents = null,Object? vatPercent = null,Object? sourceNumber = null,Object? vatCategory = null,Object? netCents = freezed,Object? taxCents = null,Object? text = freezed,Object? commercial = freezed,}) {
  return _then(InvoiceLine(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,quantity: null == quantity ? _self.quantity : quantity // ignore: cast_nullable_to_non_nullable
as int,amountCents: null == amountCents ? _self.amountCents : amountCents // ignore: cast_nullable_to_non_nullable
as int,vatPercent: null == vatPercent ? _self.vatPercent : vatPercent // ignore: cast_nullable_to_non_nullable
as double,sourceNumber: null == sourceNumber ? _self.sourceNumber : sourceNumber // ignore: cast_nullable_to_non_nullable
as String,vatCategory: null == vatCategory ? _self.vatCategory : vatCategory // ignore: cast_nullable_to_non_nullable
as String,netCents: freezed == netCents ? _self.netCents : netCents // ignore: cast_nullable_to_non_nullable
as int?,taxCents: null == taxCents ? _self.taxCents : taxCents // ignore: cast_nullable_to_non_nullable
as int,text: freezed == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>?,commercial: freezed == commercial ? _self.commercial : commercial // ignore: cast_nullable_to_non_nullable
as CommercialLine?,
  ));
}

}


/// Adds pattern-matching-related methods to [InvoiceLine].
extension InvoiceLinePatterns on InvoiceLine {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InvoiceLine value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InvoiceLine() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InvoiceLine value)  $default,){
final _that = this;
switch (_that) {
case _InvoiceLine():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InvoiceLine value)?  $default,){
final _that = this;
switch (_that) {
case _InvoiceLine() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String kind,  String label,  int quantity,  int amountCents,  double vatPercent,  String sourceNumber,  String vatCategory,  int? netCents,  int taxCents,  Map<String, Object?>? text,  CommercialLine? commercial)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InvoiceLine() when $default != null:
return $default(_that.kind,_that.label,_that.quantity,_that.amountCents,_that.vatPercent,_that.sourceNumber,_that.vatCategory,_that.netCents,_that.taxCents,_that.text,_that.commercial);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String kind,  String label,  int quantity,  int amountCents,  double vatPercent,  String sourceNumber,  String vatCategory,  int? netCents,  int taxCents,  Map<String, Object?>? text,  CommercialLine? commercial)  $default,) {final _that = this;
switch (_that) {
case _InvoiceLine():
return $default(_that.kind,_that.label,_that.quantity,_that.amountCents,_that.vatPercent,_that.sourceNumber,_that.vatCategory,_that.netCents,_that.taxCents,_that.text,_that.commercial);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String kind,  String label,  int quantity,  int amountCents,  double vatPercent,  String sourceNumber,  String vatCategory,  int? netCents,  int taxCents,  Map<String, Object?>? text,  CommercialLine? commercial)?  $default,) {final _that = this;
switch (_that) {
case _InvoiceLine() when $default != null:
return $default(_that.kind,_that.label,_that.quantity,_that.amountCents,_that.vatPercent,_that.sourceNumber,_that.vatCategory,_that.netCents,_that.taxCents,_that.text,_that.commercial);case _:
  return null;

}
}

}

/// @nodoc


class _InvoiceLine implements InvoiceLine {
  const _InvoiceLine({this.kind = '', required this.label, this.quantity = 1, required this.amountCents, this.vatPercent = 0.0, this.sourceNumber = '', this.vatCategory = '', this.netCents, this.taxCents = 0,  Map<String, Object?>? text, this.commercial}): _text = text;
  

@override@JsonKey() final  String kind;
@override final  String label;
@override@JsonKey() final  int quantity;
@override final  int amountCents;
/// The VAT rate this position was taxed at (0072). Prices are
/// INCLUSIVE, so [amountCents] is the gross and the tax is extracted
/// from it with `vatSplit`. 0 = no VAT (every pre-0072 line, and every
/// credit — money moving is not a supply).
@override@JsonKey() final  double vatPercent;
/// #831 — on a settlement, the number of the source invoice this
/// position was carried over from; '' on every other document.
@override@JsonKey() final  String sourceNumber;
/// #2356 — the EN 16931 category the server froze on this line (S, Z,
/// E, O, AE, G; 0403); '' on a line issued before it, where readers
/// derive the category from the rate and the regime as they always did.
@override@JsonKey() final  String vatCategory;
/// #2362 — a sales-tax line: the price quoted ([amountCents] adds its
/// [taxCents]); null on a VAT document, where [amountCents] is quoted.
@override final  int? netCents;
@override@JsonKey() final  int taxCents;
/// #3809 — [label] as frozen facts (`{kind, version, values}`), or null.
 final  Map<String, Object?>? _text;
/// #3809 — [label] as frozen facts (`{kind, version, values}`), or null.
@override Map<String, Object?>? get text {
  final value = _text;
  if (value == null) return null;
  if (_text is EqualUnmodifiableMapView) return _text;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

/// #4162 — a `commercial` line's exact facts; read `quantityText`.
@override final  CommercialLine? commercial;

/// Create a copy of InvoiceLine
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InvoiceLineCopyWith<_InvoiceLine> get copyWith => __$InvoiceLineCopyWithImpl<_InvoiceLine>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InvoiceLine&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.label, label) || other.label == label)&&(identical(other.quantity, quantity) || other.quantity == quantity)&&(identical(other.amountCents, amountCents) || other.amountCents == amountCents)&&(identical(other.vatPercent, vatPercent) || other.vatPercent == vatPercent)&&(identical(other.sourceNumber, sourceNumber) || other.sourceNumber == sourceNumber)&&(identical(other.vatCategory, vatCategory) || other.vatCategory == vatCategory)&&(identical(other.netCents, netCents) || other.netCents == netCents)&&(identical(other.taxCents, taxCents) || other.taxCents == taxCents)&&const DeepCollectionEquality().equals(other.text, _text)&&(identical(other.commercial, commercial) || other.commercial == commercial));
}


@override
int get hashCode {
    return Object.hash(runtimeType,kind,label,quantity,amountCents,vatPercent,sourceNumber,vatCategory,netCents,taxCents,const DeepCollectionEquality().hash(_text),commercial);
}

@override
String toString() {
    return 'InvoiceLine(kind: $kind, label: $label, quantity: $quantity, amountCents: $amountCents, vatPercent: $vatPercent, sourceNumber: $sourceNumber, vatCategory: $vatCategory, netCents: $netCents, taxCents: $taxCents, text: $text, commercial: $commercial)';
}


}

/// @nodoc
abstract mixin class _$InvoiceLineCopyWith<$Res> implements $InvoiceLineCopyWith<$Res> {
  factory _$InvoiceLineCopyWith(_InvoiceLine value, $Res Function(_InvoiceLine) _then) = __$InvoiceLineCopyWithImpl;
@override @useResult
$Res call({
 String kind, String label, int quantity, int amountCents, double vatPercent, String sourceNumber, String vatCategory, int? netCents, int taxCents, Map<String, Object?>? text, CommercialLine? commercial
});




}
/// @nodoc
class __$InvoiceLineCopyWithImpl<$Res>
    implements _$InvoiceLineCopyWith<$Res> {
  __$InvoiceLineCopyWithImpl(this._self, this._then);

  final _InvoiceLine _self;
  final $Res Function(_InvoiceLine) _then;

/// Create a copy of InvoiceLine
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? kind = null,Object? label = null,Object? quantity = null,Object? amountCents = null,Object? vatPercent = null,Object? sourceNumber = null,Object? vatCategory = null,Object? netCents = freezed,Object? taxCents = null,Object? text = freezed,Object? commercial = freezed,}) {
  return _then(_InvoiceLine(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,quantity: null == quantity ? _self.quantity : quantity // ignore: cast_nullable_to_non_nullable
as int,amountCents: null == amountCents ? _self.amountCents : amountCents // ignore: cast_nullable_to_non_nullable
as int,vatPercent: null == vatPercent ? _self.vatPercent : vatPercent // ignore: cast_nullable_to_non_nullable
as double,sourceNumber: null == sourceNumber ? _self.sourceNumber : sourceNumber // ignore: cast_nullable_to_non_nullable
as String,vatCategory: null == vatCategory ? _self.vatCategory : vatCategory // ignore: cast_nullable_to_non_nullable
as String,netCents: freezed == netCents ? _self.netCents : netCents // ignore: cast_nullable_to_non_nullable
as int?,taxCents: null == taxCents ? _self.taxCents : taxCents // ignore: cast_nullable_to_non_nullable
as int,text: freezed == text ? _self._text : text // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>?,commercial: freezed == commercial ? _self.commercial : commercial // ignore: cast_nullable_to_non_nullable
as CommercialLine?,
  ));
}


}

/// @nodoc
mixin _$InvoiceDetailEntry {

 String get on; String get category; String get label; int get amountCents; Map<String, Object?>? get text;
/// Create a copy of InvoiceDetailEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InvoiceDetailEntryCopyWith<InvoiceDetailEntry> get copyWith => _$InvoiceDetailEntryCopyWithImpl<InvoiceDetailEntry>(this as InvoiceDetailEntry, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as InvoiceDetailEntry;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InvoiceDetailEntry&&(identical(other.on, _this.on) || other.on == _this.on)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.label, _this.label) || other.label == _this.label)&&(identical(other.amountCents, _this.amountCents) || other.amountCents == _this.amountCents)&&const DeepCollectionEquality().equals(other.text, _this.text));
}


@override
int get hashCode {
  final _this = this as InvoiceDetailEntry;
  return Object.hash(runtimeType,_this.on,_this.category,_this.label,_this.amountCents,const DeepCollectionEquality().hash(_this.text));
}

@override
String toString() {
  final _this = this as InvoiceDetailEntry;
  return 'InvoiceDetailEntry(on: ${_this.on}, category: ${_this.category}, label: ${_this.label}, amountCents: ${_this.amountCents}, text: ${_this.text})';
}


}

/// @nodoc
abstract mixin class $InvoiceDetailEntryCopyWith<$Res>  {
  factory $InvoiceDetailEntryCopyWith(InvoiceDetailEntry value, $Res Function(InvoiceDetailEntry) _then) = _$InvoiceDetailEntryCopyWithImpl;
@useResult
$Res call({
 String on, String category, String label, int amountCents, Map<String, Object?>? text
});




}
/// @nodoc
class _$InvoiceDetailEntryCopyWithImpl<$Res>
    implements $InvoiceDetailEntryCopyWith<$Res> {
  _$InvoiceDetailEntryCopyWithImpl(this._self, this._then);

  final InvoiceDetailEntry _self;
  final $Res Function(InvoiceDetailEntry) _then;

/// Create a copy of InvoiceDetailEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? on = null,Object? category = null,Object? label = null,Object? amountCents = null,Object? text = freezed,}) {
  return _then(InvoiceDetailEntry(
on: null == on ? _self.on : on // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,amountCents: null == amountCents ? _self.amountCents : amountCents // ignore: cast_nullable_to_non_nullable
as int,text: freezed == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>?,
  ));
}

}


/// Adds pattern-matching-related methods to [InvoiceDetailEntry].
extension InvoiceDetailEntryPatterns on InvoiceDetailEntry {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InvoiceDetailEntry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InvoiceDetailEntry() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InvoiceDetailEntry value)  $default,){
final _that = this;
switch (_that) {
case _InvoiceDetailEntry():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InvoiceDetailEntry value)?  $default,){
final _that = this;
switch (_that) {
case _InvoiceDetailEntry() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String on,  String category,  String label,  int amountCents,  Map<String, Object?>? text)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InvoiceDetailEntry() when $default != null:
return $default(_that.on,_that.category,_that.label,_that.amountCents,_that.text);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String on,  String category,  String label,  int amountCents,  Map<String, Object?>? text)  $default,) {final _that = this;
switch (_that) {
case _InvoiceDetailEntry():
return $default(_that.on,_that.category,_that.label,_that.amountCents,_that.text);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String on,  String category,  String label,  int amountCents,  Map<String, Object?>? text)?  $default,) {final _that = this;
switch (_that) {
case _InvoiceDetailEntry() when $default != null:
return $default(_that.on,_that.category,_that.label,_that.amountCents,_that.text);case _:
  return null;

}
}

}

/// @nodoc


class _InvoiceDetailEntry implements InvoiceDetailEntry {
  const _InvoiceDetailEntry({required this.on, required this.category, this.label = '', required this.amountCents,  Map<String, Object?>? text}): _text = text;
  

@override final  String on;
@override final  String category;
@override@JsonKey() final  String label;
@override final  int amountCents;
 final  Map<String, Object?>? _text;
@override Map<String, Object?>? get text {
  final value = _text;
  if (value == null) return null;
  if (_text is EqualUnmodifiableMapView) return _text;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}


/// Create a copy of InvoiceDetailEntry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InvoiceDetailEntryCopyWith<_InvoiceDetailEntry> get copyWith => __$InvoiceDetailEntryCopyWithImpl<_InvoiceDetailEntry>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InvoiceDetailEntry&&(identical(other.on, on) || other.on == on)&&(identical(other.category, category) || other.category == category)&&(identical(other.label, label) || other.label == label)&&(identical(other.amountCents, amountCents) || other.amountCents == amountCents)&&const DeepCollectionEquality().equals(other.text, _text));
}


@override
int get hashCode {
    return Object.hash(runtimeType,on,category,label,amountCents,const DeepCollectionEquality().hash(_text));
}

@override
String toString() {
    return 'InvoiceDetailEntry(on: $on, category: $category, label: $label, amountCents: $amountCents, text: $text)';
}


}

/// @nodoc
abstract mixin class _$InvoiceDetailEntryCopyWith<$Res> implements $InvoiceDetailEntryCopyWith<$Res> {
  factory _$InvoiceDetailEntryCopyWith(_InvoiceDetailEntry value, $Res Function(_InvoiceDetailEntry) _then) = __$InvoiceDetailEntryCopyWithImpl;
@override @useResult
$Res call({
 String on, String category, String label, int amountCents, Map<String, Object?>? text
});




}
/// @nodoc
class __$InvoiceDetailEntryCopyWithImpl<$Res>
    implements _$InvoiceDetailEntryCopyWith<$Res> {
  __$InvoiceDetailEntryCopyWithImpl(this._self, this._then);

  final _InvoiceDetailEntry _self;
  final $Res Function(_InvoiceDetailEntry) _then;

/// Create a copy of InvoiceDetailEntry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? on = null,Object? category = null,Object? label = null,Object? amountCents = null,Object? text = freezed,}) {
  return _then(_InvoiceDetailEntry(
on: null == on ? _self.on : on // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,amountCents: null == amountCents ? _self.amountCents : amountCents // ignore: cast_nullable_to_non_nullable
as int,text: freezed == text ? _self._text : text // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>?,
  ));
}


}

/// @nodoc
mixin _$InvoiceAttendance {

 String get startsAt; String get endsAt; String get space;/// #946 — the site the reservation stood at ('' for the default).
 String get site; String get status;
/// Create a copy of InvoiceAttendance
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InvoiceAttendanceCopyWith<InvoiceAttendance> get copyWith => _$InvoiceAttendanceCopyWithImpl<InvoiceAttendance>(this as InvoiceAttendance, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as InvoiceAttendance;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InvoiceAttendance&&(identical(other.startsAt, _this.startsAt) || other.startsAt == _this.startsAt)&&(identical(other.endsAt, _this.endsAt) || other.endsAt == _this.endsAt)&&(identical(other.space, _this.space) || other.space == _this.space)&&(identical(other.site, _this.site) || other.site == _this.site)&&(identical(other.status, _this.status) || other.status == _this.status));
}


@override
int get hashCode {
  final _this = this as InvoiceAttendance;
  return Object.hash(runtimeType,_this.startsAt,_this.endsAt,_this.space,_this.site,_this.status);
}

@override
String toString() {
  final _this = this as InvoiceAttendance;
  return 'InvoiceAttendance(startsAt: ${_this.startsAt}, endsAt: ${_this.endsAt}, space: ${_this.space}, site: ${_this.site}, status: ${_this.status})';
}


}

/// @nodoc
abstract mixin class $InvoiceAttendanceCopyWith<$Res>  {
  factory $InvoiceAttendanceCopyWith(InvoiceAttendance value, $Res Function(InvoiceAttendance) _then) = _$InvoiceAttendanceCopyWithImpl;
@useResult
$Res call({
 String startsAt, String endsAt, String space, String site, String status
});




}
/// @nodoc
class _$InvoiceAttendanceCopyWithImpl<$Res>
    implements $InvoiceAttendanceCopyWith<$Res> {
  _$InvoiceAttendanceCopyWithImpl(this._self, this._then);

  final InvoiceAttendance _self;
  final $Res Function(InvoiceAttendance) _then;

/// Create a copy of InvoiceAttendance
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? startsAt = null,Object? endsAt = null,Object? space = null,Object? site = null,Object? status = null,}) {
  return _then(InvoiceAttendance(
startsAt: null == startsAt ? _self.startsAt : startsAt // ignore: cast_nullable_to_non_nullable
as String,endsAt: null == endsAt ? _self.endsAt : endsAt // ignore: cast_nullable_to_non_nullable
as String,space: null == space ? _self.space : space // ignore: cast_nullable_to_non_nullable
as String,site: null == site ? _self.site : site // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [InvoiceAttendance].
extension InvoiceAttendancePatterns on InvoiceAttendance {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InvoiceAttendance value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InvoiceAttendance() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InvoiceAttendance value)  $default,){
final _that = this;
switch (_that) {
case _InvoiceAttendance():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InvoiceAttendance value)?  $default,){
final _that = this;
switch (_that) {
case _InvoiceAttendance() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String startsAt,  String endsAt,  String space,  String site,  String status)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InvoiceAttendance() when $default != null:
return $default(_that.startsAt,_that.endsAt,_that.space,_that.site,_that.status);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String startsAt,  String endsAt,  String space,  String site,  String status)  $default,) {final _that = this;
switch (_that) {
case _InvoiceAttendance():
return $default(_that.startsAt,_that.endsAt,_that.space,_that.site,_that.status);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String startsAt,  String endsAt,  String space,  String site,  String status)?  $default,) {final _that = this;
switch (_that) {
case _InvoiceAttendance() when $default != null:
return $default(_that.startsAt,_that.endsAt,_that.space,_that.site,_that.status);case _:
  return null;

}
}

}

/// @nodoc


class _InvoiceAttendance implements InvoiceAttendance {
  const _InvoiceAttendance({required this.startsAt, required this.endsAt, this.space = '', this.site = '', this.status = ''});
  

@override final  String startsAt;
@override final  String endsAt;
@override@JsonKey() final  String space;
/// #946 — the site the reservation stood at ('' for the default).
@override@JsonKey() final  String site;
@override@JsonKey() final  String status;

/// Create a copy of InvoiceAttendance
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InvoiceAttendanceCopyWith<_InvoiceAttendance> get copyWith => __$InvoiceAttendanceCopyWithImpl<_InvoiceAttendance>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InvoiceAttendance&&(identical(other.startsAt, startsAt) || other.startsAt == startsAt)&&(identical(other.endsAt, endsAt) || other.endsAt == endsAt)&&(identical(other.space, space) || other.space == space)&&(identical(other.site, site) || other.site == site)&&(identical(other.status, status) || other.status == status));
}


@override
int get hashCode {
    return Object.hash(runtimeType,startsAt,endsAt,space,site,status);
}

@override
String toString() {
    return 'InvoiceAttendance(startsAt: $startsAt, endsAt: $endsAt, space: $space, site: $site, status: $status)';
}


}

/// @nodoc
abstract mixin class _$InvoiceAttendanceCopyWith<$Res> implements $InvoiceAttendanceCopyWith<$Res> {
  factory _$InvoiceAttendanceCopyWith(_InvoiceAttendance value, $Res Function(_InvoiceAttendance) _then) = __$InvoiceAttendanceCopyWithImpl;
@override @useResult
$Res call({
 String startsAt, String endsAt, String space, String site, String status
});




}
/// @nodoc
class __$InvoiceAttendanceCopyWithImpl<$Res>
    implements _$InvoiceAttendanceCopyWith<$Res> {
  __$InvoiceAttendanceCopyWithImpl(this._self, this._then);

  final _InvoiceAttendance _self;
  final $Res Function(_InvoiceAttendance) _then;

/// Create a copy of InvoiceAttendance
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? startsAt = null,Object? endsAt = null,Object? space = null,Object? site = null,Object? status = null,}) {
  return _then(_InvoiceAttendance(
startsAt: null == startsAt ? _self.startsAt : startsAt // ignore: cast_nullable_to_non_nullable
as String,endsAt: null == endsAt ? _self.endsAt : endsAt // ignore: cast_nullable_to_non_nullable
as String,space: null == space ? _self.space : space // ignore: cast_nullable_to_non_nullable
as String,site: null == site ? _self.site : site // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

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
 String? get bankReference;
/// Create a copy of InvoiceMatch
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InvoiceMatchCopyWith<InvoiceMatch> get copyWith => _$InvoiceMatchCopyWithImpl<InvoiceMatch>(this as InvoiceMatch, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as InvoiceMatch;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InvoiceMatch&&(identical(other.invoiceId, _this.invoiceId) || other.invoiceId == _this.invoiceId)&&(identical(other.paidCents, _this.paidCents) || other.paidCents == _this.paidCents)&&(identical(other.resolution, _this.resolution) || other.resolution == _this.resolution)&&(identical(other.note, _this.note) || other.note == _this.note)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.paymentLedgerId, _this.paymentLedgerId) || other.paymentLedgerId == _this.paymentLedgerId)&&(identical(other.matchedAt, _this.matchedAt) || other.matchedAt == _this.matchedAt)&&(identical(other.byName, _this.byName) || other.byName == _this.byName)&&(identical(other.writeoffAt, _this.writeoffAt) || other.writeoffAt == _this.writeoffAt)&&(identical(other.eventId, _this.eventId) || other.eventId == _this.eventId)&&(identical(other.valueDate, _this.valueDate) || other.valueDate == _this.valueDate)&&(identical(other.bankReference, _this.bankReference) || other.bankReference == _this.bankReference));
}


@override
int get hashCode {
  final _this = this as InvoiceMatch;
  return Object.hash(runtimeType,_this.invoiceId,_this.paidCents,_this.resolution,_this.note,_this.status,_this.paymentLedgerId,_this.matchedAt,_this.byName,_this.writeoffAt,_this.eventId,_this.valueDate,_this.bankReference);
}

@override
String toString() {
  final _this = this as InvoiceMatch;
  return 'InvoiceMatch(invoiceId: ${_this.invoiceId}, paidCents: ${_this.paidCents}, resolution: ${_this.resolution}, note: ${_this.note}, status: ${_this.status}, paymentLedgerId: ${_this.paymentLedgerId}, matchedAt: ${_this.matchedAt}, byName: ${_this.byName}, writeoffAt: ${_this.writeoffAt}, eventId: ${_this.eventId}, valueDate: ${_this.valueDate}, bankReference: ${_this.bankReference})';
}


}

/// @nodoc
abstract mixin class $InvoiceMatchCopyWith<$Res>  {
  factory $InvoiceMatchCopyWith(InvoiceMatch value, $Res Function(InvoiceMatch) _then) = _$InvoiceMatchCopyWithImpl;
@useResult
$Res call({
 String invoiceId, int paidCents, String resolution, String note, String status, String? paymentLedgerId, DateTime matchedAt, String byName, DateTime? writeoffAt, String? eventId, DateTime? valueDate, String? bankReference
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
@pragma('vm:prefer-inline') @override $Res call({Object? invoiceId = null,Object? paidCents = null,Object? resolution = null,Object? note = null,Object? status = null,Object? paymentLedgerId = freezed,Object? matchedAt = null,Object? byName = null,Object? writeoffAt = freezed,Object? eventId = freezed,Object? valueDate = freezed,Object? bankReference = freezed,}) {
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
as String?,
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String invoiceId,  int paidCents,  String resolution,  String note,  String status,  String? paymentLedgerId,  DateTime matchedAt,  String byName,  DateTime? writeoffAt,  String? eventId,  DateTime? valueDate,  String? bankReference)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InvoiceMatch() when $default != null:
return $default(_that.invoiceId,_that.paidCents,_that.resolution,_that.note,_that.status,_that.paymentLedgerId,_that.matchedAt,_that.byName,_that.writeoffAt,_that.eventId,_that.valueDate,_that.bankReference);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String invoiceId,  int paidCents,  String resolution,  String note,  String status,  String? paymentLedgerId,  DateTime matchedAt,  String byName,  DateTime? writeoffAt,  String? eventId,  DateTime? valueDate,  String? bankReference)  $default,) {final _that = this;
switch (_that) {
case _InvoiceMatch():
return $default(_that.invoiceId,_that.paidCents,_that.resolution,_that.note,_that.status,_that.paymentLedgerId,_that.matchedAt,_that.byName,_that.writeoffAt,_that.eventId,_that.valueDate,_that.bankReference);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String invoiceId,  int paidCents,  String resolution,  String note,  String status,  String? paymentLedgerId,  DateTime matchedAt,  String byName,  DateTime? writeoffAt,  String? eventId,  DateTime? valueDate,  String? bankReference)?  $default,) {final _that = this;
switch (_that) {
case _InvoiceMatch() when $default != null:
return $default(_that.invoiceId,_that.paidCents,_that.resolution,_that.note,_that.status,_that.paymentLedgerId,_that.matchedAt,_that.byName,_that.writeoffAt,_that.eventId,_that.valueDate,_that.bankReference);case _:
  return null;

}
}

}

/// @nodoc


class _InvoiceMatch extends InvoiceMatch {
  const _InvoiceMatch({required this.invoiceId, required this.paidCents, required this.resolution, this.note = '', this.status = 'confirmed', this.paymentLedgerId, required this.matchedAt, this.byName = '', this.writeoffAt, this.eventId, this.valueDate, this.bankReference}): super._();
  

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

/// Create a copy of InvoiceMatch
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InvoiceMatchCopyWith<_InvoiceMatch> get copyWith => __$InvoiceMatchCopyWithImpl<_InvoiceMatch>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InvoiceMatch&&(identical(other.invoiceId, invoiceId) || other.invoiceId == invoiceId)&&(identical(other.paidCents, paidCents) || other.paidCents == paidCents)&&(identical(other.resolution, resolution) || other.resolution == resolution)&&(identical(other.note, note) || other.note == note)&&(identical(other.status, status) || other.status == status)&&(identical(other.paymentLedgerId, paymentLedgerId) || other.paymentLedgerId == paymentLedgerId)&&(identical(other.matchedAt, matchedAt) || other.matchedAt == matchedAt)&&(identical(other.byName, byName) || other.byName == byName)&&(identical(other.writeoffAt, writeoffAt) || other.writeoffAt == writeoffAt)&&(identical(other.eventId, eventId) || other.eventId == eventId)&&(identical(other.valueDate, valueDate) || other.valueDate == valueDate)&&(identical(other.bankReference, bankReference) || other.bankReference == bankReference));
}


@override
int get hashCode {
    return Object.hash(runtimeType,invoiceId,paidCents,resolution,note,status,paymentLedgerId,matchedAt,byName,writeoffAt,eventId,valueDate,bankReference);
}

@override
String toString() {
    return 'InvoiceMatch(invoiceId: $invoiceId, paidCents: $paidCents, resolution: $resolution, note: $note, status: $status, paymentLedgerId: $paymentLedgerId, matchedAt: $matchedAt, byName: $byName, writeoffAt: $writeoffAt, eventId: $eventId, valueDate: $valueDate, bankReference: $bankReference)';
}


}

/// @nodoc
abstract mixin class _$InvoiceMatchCopyWith<$Res> implements $InvoiceMatchCopyWith<$Res> {
  factory _$InvoiceMatchCopyWith(_InvoiceMatch value, $Res Function(_InvoiceMatch) _then) = __$InvoiceMatchCopyWithImpl;
@override @useResult
$Res call({
 String invoiceId, int paidCents, String resolution, String note, String status, String? paymentLedgerId, DateTime matchedAt, String byName, DateTime? writeoffAt, String? eventId, DateTime? valueDate, String? bankReference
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
@override @pragma('vm:prefer-inline') $Res call({Object? invoiceId = null,Object? paidCents = null,Object? resolution = null,Object? note = null,Object? status = null,Object? paymentLedgerId = freezed,Object? matchedAt = null,Object? byName = null,Object? writeoffAt = freezed,Object? eventId = freezed,Object? valueDate = freezed,Object? bankReference = freezed,}) {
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
as String?,
  ));
}


}

/// @nodoc
mixin _$InvoiceParty {

 String get name;/// #886 — the organisation the person is invoiced through (BT-45,
/// the buyer's trading name); '' for a private person.
 String get company;/// #912 — the title the client asked to be addressed by, as a code;
/// each reader prints it in its own language.
 String get courtesy;/// #912 — the PERSON inside the organisation, when [name] is the
/// company. Frozen apart so the block can name them under it.
 String get person;/// BT-35 — one line; legacy free-text addresses land here whole.
 String get street;/// BT-37.
 String get city;/// BT-38.
 String get postalCode;/// BT-40 / BT-55 — ISO 3166-1 alpha-2, mandatory on both parties.
 String get country;/// BT-31 (seller) / BT-48 (buyer).
 String get vatId;/// BT-30, the company register number — the seller identifier a
/// category-O invoice is allowed to carry.
 String get legalId;/// #928 — the buyer's member number ("N° adhérent"), frozen at issue.
 String get memberNumber;/// #946 — the site this party stands at (the seller's document site).
 String get site;/// #946 — whether that site is the workspace's default one; a
/// document at another site prints the site's name and address.
 bool get siteDefault;/// Wire value of [VatRegime]; seller only.
 String get vatRegime;/// Free-text exemption reason (BT-120); seller only.
 String get taxExemptionReason;/// #886 — the contact the document is sent to (BT-43 / BT-42).
 String get email; String get phone;/// #922 — BT-10, the buyer reference: Chorus Pro's *code service
/// exécutant*. Buyer only; frozen at issue.
 String get reference;/// #922 — buyer: BT-13, the purchase order (*numéro d'engagement*).
/// #4736 — seller: BT-14, the sales order invoiced. Frozen at issue.
 String get orderReference;/// #2358 — BT-34 (seller) / BT-49 (buyer), the electronic address a
/// network delivers to: a Peppol participant id, the French
/// directory address, an SdI recipient code or PEC mailbox.
 String get endpointId;/// #2358 — the EAS scheme of [endpointId] ('0009' SIRET, '0225' the
/// French directory, '0208' a Belgian enterprise number, '9930' a
/// German VAT id, 'EM' an e-mail address).
 String get endpointScheme;/// #2358 — BT-39 / BT-54, the country subdivision: the ISO 3166-2
/// county a CIUS-RO address must name ('RO-B'), the Italian province.
 String get subdivision;/// BG-11 — who answers for the seller's VAT in the country it sells in;
/// null when it has nobody. Seller only.
 TaxRepresentative? get taxRepresentative;
/// Create a copy of InvoiceParty
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InvoicePartyCopyWith<InvoiceParty> get copyWith => _$InvoicePartyCopyWithImpl<InvoiceParty>(this as InvoiceParty, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as InvoiceParty;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InvoiceParty&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.company, _this.company) || other.company == _this.company)&&(identical(other.courtesy, _this.courtesy) || other.courtesy == _this.courtesy)&&(identical(other.person, _this.person) || other.person == _this.person)&&(identical(other.street, _this.street) || other.street == _this.street)&&(identical(other.city, _this.city) || other.city == _this.city)&&(identical(other.postalCode, _this.postalCode) || other.postalCode == _this.postalCode)&&(identical(other.country, _this.country) || other.country == _this.country)&&(identical(other.vatId, _this.vatId) || other.vatId == _this.vatId)&&(identical(other.legalId, _this.legalId) || other.legalId == _this.legalId)&&(identical(other.memberNumber, _this.memberNumber) || other.memberNumber == _this.memberNumber)&&(identical(other.site, _this.site) || other.site == _this.site)&&(identical(other.siteDefault, _this.siteDefault) || other.siteDefault == _this.siteDefault)&&(identical(other.vatRegime, _this.vatRegime) || other.vatRegime == _this.vatRegime)&&(identical(other.taxExemptionReason, _this.taxExemptionReason) || other.taxExemptionReason == _this.taxExemptionReason)&&(identical(other.email, _this.email) || other.email == _this.email)&&(identical(other.phone, _this.phone) || other.phone == _this.phone)&&(identical(other.reference, _this.reference) || other.reference == _this.reference)&&(identical(other.orderReference, _this.orderReference) || other.orderReference == _this.orderReference)&&(identical(other.endpointId, _this.endpointId) || other.endpointId == _this.endpointId)&&(identical(other.endpointScheme, _this.endpointScheme) || other.endpointScheme == _this.endpointScheme)&&(identical(other.subdivision, _this.subdivision) || other.subdivision == _this.subdivision)&&(identical(other.taxRepresentative, _this.taxRepresentative) || other.taxRepresentative == _this.taxRepresentative));
}


@override
int get hashCode {
  final _this = this as InvoiceParty;
  return Object.hashAll([runtimeType,_this.name,_this.company,_this.courtesy,_this.person,_this.street,_this.city,_this.postalCode,_this.country,_this.vatId,_this.legalId,_this.memberNumber,_this.site,_this.siteDefault,_this.vatRegime,_this.taxExemptionReason,_this.email,_this.phone,_this.reference,_this.orderReference,_this.endpointId,_this.endpointScheme,_this.subdivision,_this.taxRepresentative]);
}

@override
String toString() {
  final _this = this as InvoiceParty;
  return 'InvoiceParty(name: ${_this.name}, company: ${_this.company}, courtesy: ${_this.courtesy}, person: ${_this.person}, street: ${_this.street}, city: ${_this.city}, postalCode: ${_this.postalCode}, country: ${_this.country}, vatId: ${_this.vatId}, legalId: ${_this.legalId}, memberNumber: ${_this.memberNumber}, site: ${_this.site}, siteDefault: ${_this.siteDefault}, vatRegime: ${_this.vatRegime}, taxExemptionReason: ${_this.taxExemptionReason}, email: ${_this.email}, phone: ${_this.phone}, reference: ${_this.reference}, orderReference: ${_this.orderReference}, endpointId: ${_this.endpointId}, endpointScheme: ${_this.endpointScheme}, subdivision: ${_this.subdivision}, taxRepresentative: ${_this.taxRepresentative})';
}


}

/// @nodoc
abstract mixin class $InvoicePartyCopyWith<$Res>  {
  factory $InvoicePartyCopyWith(InvoiceParty value, $Res Function(InvoiceParty) _then) = _$InvoicePartyCopyWithImpl;
@useResult
$Res call({
 String name, String company, String courtesy, String person, String street, String city, String postalCode, String country, String vatId, String legalId, String memberNumber, String site, bool siteDefault, String vatRegime, String taxExemptionReason, String email, String phone, String reference, String orderReference, String endpointId, String endpointScheme, String subdivision, TaxRepresentative? taxRepresentative
});




}
/// @nodoc
class _$InvoicePartyCopyWithImpl<$Res>
    implements $InvoicePartyCopyWith<$Res> {
  _$InvoicePartyCopyWithImpl(this._self, this._then);

  final InvoiceParty _self;
  final $Res Function(InvoiceParty) _then;

/// Create a copy of InvoiceParty
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? name = null,Object? company = null,Object? courtesy = null,Object? person = null,Object? street = null,Object? city = null,Object? postalCode = null,Object? country = null,Object? vatId = null,Object? legalId = null,Object? memberNumber = null,Object? site = null,Object? siteDefault = null,Object? vatRegime = null,Object? taxExemptionReason = null,Object? email = null,Object? phone = null,Object? reference = null,Object? orderReference = null,Object? endpointId = null,Object? endpointScheme = null,Object? subdivision = null,Object? taxRepresentative = freezed,}) {
  return _then(InvoiceParty(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,company: null == company ? _self.company : company // ignore: cast_nullable_to_non_nullable
as String,courtesy: null == courtesy ? _self.courtesy : courtesy // ignore: cast_nullable_to_non_nullable
as String,person: null == person ? _self.person : person // ignore: cast_nullable_to_non_nullable
as String,street: null == street ? _self.street : street // ignore: cast_nullable_to_non_nullable
as String,city: null == city ? _self.city : city // ignore: cast_nullable_to_non_nullable
as String,postalCode: null == postalCode ? _self.postalCode : postalCode // ignore: cast_nullable_to_non_nullable
as String,country: null == country ? _self.country : country // ignore: cast_nullable_to_non_nullable
as String,vatId: null == vatId ? _self.vatId : vatId // ignore: cast_nullable_to_non_nullable
as String,legalId: null == legalId ? _self.legalId : legalId // ignore: cast_nullable_to_non_nullable
as String,memberNumber: null == memberNumber ? _self.memberNumber : memberNumber // ignore: cast_nullable_to_non_nullable
as String,site: null == site ? _self.site : site // ignore: cast_nullable_to_non_nullable
as String,siteDefault: null == siteDefault ? _self.siteDefault : siteDefault // ignore: cast_nullable_to_non_nullable
as bool,vatRegime: null == vatRegime ? _self.vatRegime : vatRegime // ignore: cast_nullable_to_non_nullable
as String,taxExemptionReason: null == taxExemptionReason ? _self.taxExemptionReason : taxExemptionReason // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,phone: null == phone ? _self.phone : phone // ignore: cast_nullable_to_non_nullable
as String,reference: null == reference ? _self.reference : reference // ignore: cast_nullable_to_non_nullable
as String,orderReference: null == orderReference ? _self.orderReference : orderReference // ignore: cast_nullable_to_non_nullable
as String,endpointId: null == endpointId ? _self.endpointId : endpointId // ignore: cast_nullable_to_non_nullable
as String,endpointScheme: null == endpointScheme ? _self.endpointScheme : endpointScheme // ignore: cast_nullable_to_non_nullable
as String,subdivision: null == subdivision ? _self.subdivision : subdivision // ignore: cast_nullable_to_non_nullable
as String,taxRepresentative: freezed == taxRepresentative ? _self.taxRepresentative : taxRepresentative // ignore: cast_nullable_to_non_nullable
as TaxRepresentative?,
  ));
}

}


/// Adds pattern-matching-related methods to [InvoiceParty].
extension InvoicePartyPatterns on InvoiceParty {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InvoiceParty value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InvoiceParty() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InvoiceParty value)  $default,){
final _that = this;
switch (_that) {
case _InvoiceParty():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InvoiceParty value)?  $default,){
final _that = this;
switch (_that) {
case _InvoiceParty() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String name,  String company,  String courtesy,  String person,  String street,  String city,  String postalCode,  String country,  String vatId,  String legalId,  String memberNumber,  String site,  bool siteDefault,  String vatRegime,  String taxExemptionReason,  String email,  String phone,  String reference,  String orderReference,  String endpointId,  String endpointScheme,  String subdivision,  TaxRepresentative? taxRepresentative)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InvoiceParty() when $default != null:
return $default(_that.name,_that.company,_that.courtesy,_that.person,_that.street,_that.city,_that.postalCode,_that.country,_that.vatId,_that.legalId,_that.memberNumber,_that.site,_that.siteDefault,_that.vatRegime,_that.taxExemptionReason,_that.email,_that.phone,_that.reference,_that.orderReference,_that.endpointId,_that.endpointScheme,_that.subdivision,_that.taxRepresentative);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String name,  String company,  String courtesy,  String person,  String street,  String city,  String postalCode,  String country,  String vatId,  String legalId,  String memberNumber,  String site,  bool siteDefault,  String vatRegime,  String taxExemptionReason,  String email,  String phone,  String reference,  String orderReference,  String endpointId,  String endpointScheme,  String subdivision,  TaxRepresentative? taxRepresentative)  $default,) {final _that = this;
switch (_that) {
case _InvoiceParty():
return $default(_that.name,_that.company,_that.courtesy,_that.person,_that.street,_that.city,_that.postalCode,_that.country,_that.vatId,_that.legalId,_that.memberNumber,_that.site,_that.siteDefault,_that.vatRegime,_that.taxExemptionReason,_that.email,_that.phone,_that.reference,_that.orderReference,_that.endpointId,_that.endpointScheme,_that.subdivision,_that.taxRepresentative);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String name,  String company,  String courtesy,  String person,  String street,  String city,  String postalCode,  String country,  String vatId,  String legalId,  String memberNumber,  String site,  bool siteDefault,  String vatRegime,  String taxExemptionReason,  String email,  String phone,  String reference,  String orderReference,  String endpointId,  String endpointScheme,  String subdivision,  TaxRepresentative? taxRepresentative)?  $default,) {final _that = this;
switch (_that) {
case _InvoiceParty() when $default != null:
return $default(_that.name,_that.company,_that.courtesy,_that.person,_that.street,_that.city,_that.postalCode,_that.country,_that.vatId,_that.legalId,_that.memberNumber,_that.site,_that.siteDefault,_that.vatRegime,_that.taxExemptionReason,_that.email,_that.phone,_that.reference,_that.orderReference,_that.endpointId,_that.endpointScheme,_that.subdivision,_that.taxRepresentative);case _:
  return null;

}
}

}

/// @nodoc


class _InvoiceParty implements InvoiceParty {
  const _InvoiceParty({this.name = '', this.company = '', this.courtesy = '', this.person = '', this.street = '', this.city = '', this.postalCode = '', this.country = '', this.vatId = '', this.legalId = '', this.memberNumber = '', this.site = '', this.siteDefault = true, this.vatRegime = 'not_subject', this.taxExemptionReason = '', this.email = '', this.phone = '', this.reference = '', this.orderReference = '', this.endpointId = '', this.endpointScheme = '', this.subdivision = '', this.taxRepresentative});
  

@override@JsonKey() final  String name;
/// #886 — the organisation the person is invoiced through (BT-45,
/// the buyer's trading name); '' for a private person.
@override@JsonKey() final  String company;
/// #912 — the title the client asked to be addressed by, as a code;
/// each reader prints it in its own language.
@override@JsonKey() final  String courtesy;
/// #912 — the PERSON inside the organisation, when [name] is the
/// company. Frozen apart so the block can name them under it.
@override@JsonKey() final  String person;
/// BT-35 — one line; legacy free-text addresses land here whole.
@override@JsonKey() final  String street;
/// BT-37.
@override@JsonKey() final  String city;
/// BT-38.
@override@JsonKey() final  String postalCode;
/// BT-40 / BT-55 — ISO 3166-1 alpha-2, mandatory on both parties.
@override@JsonKey() final  String country;
/// BT-31 (seller) / BT-48 (buyer).
@override@JsonKey() final  String vatId;
/// BT-30, the company register number — the seller identifier a
/// category-O invoice is allowed to carry.
@override@JsonKey() final  String legalId;
/// #928 — the buyer's member number ("N° adhérent"), frozen at issue.
@override@JsonKey() final  String memberNumber;
/// #946 — the site this party stands at (the seller's document site).
@override@JsonKey() final  String site;
/// #946 — whether that site is the workspace's default one; a
/// document at another site prints the site's name and address.
@override@JsonKey() final  bool siteDefault;
/// Wire value of [VatRegime]; seller only.
@override@JsonKey() final  String vatRegime;
/// Free-text exemption reason (BT-120); seller only.
@override@JsonKey() final  String taxExemptionReason;
/// #886 — the contact the document is sent to (BT-43 / BT-42).
@override@JsonKey() final  String email;
@override@JsonKey() final  String phone;
/// #922 — BT-10, the buyer reference: Chorus Pro's *code service
/// exécutant*. Buyer only; frozen at issue.
@override@JsonKey() final  String reference;
/// #922 — buyer: BT-13, the purchase order (*numéro d'engagement*).
/// #4736 — seller: BT-14, the sales order invoiced. Frozen at issue.
@override@JsonKey() final  String orderReference;
/// #2358 — BT-34 (seller) / BT-49 (buyer), the electronic address a
/// network delivers to: a Peppol participant id, the French
/// directory address, an SdI recipient code or PEC mailbox.
@override@JsonKey() final  String endpointId;
/// #2358 — the EAS scheme of [endpointId] ('0009' SIRET, '0225' the
/// French directory, '0208' a Belgian enterprise number, '9930' a
/// German VAT id, 'EM' an e-mail address).
@override@JsonKey() final  String endpointScheme;
/// #2358 — BT-39 / BT-54, the country subdivision: the ISO 3166-2
/// county a CIUS-RO address must name ('RO-B'), the Italian province.
@override@JsonKey() final  String subdivision;
/// BG-11 — who answers for the seller's VAT in the country it sells in;
/// null when it has nobody. Seller only.
@override final  TaxRepresentative? taxRepresentative;

/// Create a copy of InvoiceParty
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InvoicePartyCopyWith<_InvoiceParty> get copyWith => __$InvoicePartyCopyWithImpl<_InvoiceParty>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InvoiceParty&&(identical(other.name, name) || other.name == name)&&(identical(other.company, company) || other.company == company)&&(identical(other.courtesy, courtesy) || other.courtesy == courtesy)&&(identical(other.person, person) || other.person == person)&&(identical(other.street, street) || other.street == street)&&(identical(other.city, city) || other.city == city)&&(identical(other.postalCode, postalCode) || other.postalCode == postalCode)&&(identical(other.country, country) || other.country == country)&&(identical(other.vatId, vatId) || other.vatId == vatId)&&(identical(other.legalId, legalId) || other.legalId == legalId)&&(identical(other.memberNumber, memberNumber) || other.memberNumber == memberNumber)&&(identical(other.site, site) || other.site == site)&&(identical(other.siteDefault, siteDefault) || other.siteDefault == siteDefault)&&(identical(other.vatRegime, vatRegime) || other.vatRegime == vatRegime)&&(identical(other.taxExemptionReason, taxExemptionReason) || other.taxExemptionReason == taxExemptionReason)&&(identical(other.email, email) || other.email == email)&&(identical(other.phone, phone) || other.phone == phone)&&(identical(other.reference, reference) || other.reference == reference)&&(identical(other.orderReference, orderReference) || other.orderReference == orderReference)&&(identical(other.endpointId, endpointId) || other.endpointId == endpointId)&&(identical(other.endpointScheme, endpointScheme) || other.endpointScheme == endpointScheme)&&(identical(other.subdivision, subdivision) || other.subdivision == subdivision)&&(identical(other.taxRepresentative, taxRepresentative) || other.taxRepresentative == taxRepresentative));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,name,company,courtesy,person,street,city,postalCode,country,vatId,legalId,memberNumber,site,siteDefault,vatRegime,taxExemptionReason,email,phone,reference,orderReference,endpointId,endpointScheme,subdivision,taxRepresentative]);
}

@override
String toString() {
    return 'InvoiceParty(name: $name, company: $company, courtesy: $courtesy, person: $person, street: $street, city: $city, postalCode: $postalCode, country: $country, vatId: $vatId, legalId: $legalId, memberNumber: $memberNumber, site: $site, siteDefault: $siteDefault, vatRegime: $vatRegime, taxExemptionReason: $taxExemptionReason, email: $email, phone: $phone, reference: $reference, orderReference: $orderReference, endpointId: $endpointId, endpointScheme: $endpointScheme, subdivision: $subdivision, taxRepresentative: $taxRepresentative)';
}


}

/// @nodoc
abstract mixin class _$InvoicePartyCopyWith<$Res> implements $InvoicePartyCopyWith<$Res> {
  factory _$InvoicePartyCopyWith(_InvoiceParty value, $Res Function(_InvoiceParty) _then) = __$InvoicePartyCopyWithImpl;
@override @useResult
$Res call({
 String name, String company, String courtesy, String person, String street, String city, String postalCode, String country, String vatId, String legalId, String memberNumber, String site, bool siteDefault, String vatRegime, String taxExemptionReason, String email, String phone, String reference, String orderReference, String endpointId, String endpointScheme, String subdivision, TaxRepresentative? taxRepresentative
});




}
/// @nodoc
class __$InvoicePartyCopyWithImpl<$Res>
    implements _$InvoicePartyCopyWith<$Res> {
  __$InvoicePartyCopyWithImpl(this._self, this._then);

  final _InvoiceParty _self;
  final $Res Function(_InvoiceParty) _then;

/// Create a copy of InvoiceParty
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? name = null,Object? company = null,Object? courtesy = null,Object? person = null,Object? street = null,Object? city = null,Object? postalCode = null,Object? country = null,Object? vatId = null,Object? legalId = null,Object? memberNumber = null,Object? site = null,Object? siteDefault = null,Object? vatRegime = null,Object? taxExemptionReason = null,Object? email = null,Object? phone = null,Object? reference = null,Object? orderReference = null,Object? endpointId = null,Object? endpointScheme = null,Object? subdivision = null,Object? taxRepresentative = freezed,}) {
  return _then(_InvoiceParty(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,company: null == company ? _self.company : company // ignore: cast_nullable_to_non_nullable
as String,courtesy: null == courtesy ? _self.courtesy : courtesy // ignore: cast_nullable_to_non_nullable
as String,person: null == person ? _self.person : person // ignore: cast_nullable_to_non_nullable
as String,street: null == street ? _self.street : street // ignore: cast_nullable_to_non_nullable
as String,city: null == city ? _self.city : city // ignore: cast_nullable_to_non_nullable
as String,postalCode: null == postalCode ? _self.postalCode : postalCode // ignore: cast_nullable_to_non_nullable
as String,country: null == country ? _self.country : country // ignore: cast_nullable_to_non_nullable
as String,vatId: null == vatId ? _self.vatId : vatId // ignore: cast_nullable_to_non_nullable
as String,legalId: null == legalId ? _self.legalId : legalId // ignore: cast_nullable_to_non_nullable
as String,memberNumber: null == memberNumber ? _self.memberNumber : memberNumber // ignore: cast_nullable_to_non_nullable
as String,site: null == site ? _self.site : site // ignore: cast_nullable_to_non_nullable
as String,siteDefault: null == siteDefault ? _self.siteDefault : siteDefault // ignore: cast_nullable_to_non_nullable
as bool,vatRegime: null == vatRegime ? _self.vatRegime : vatRegime // ignore: cast_nullable_to_non_nullable
as String,taxExemptionReason: null == taxExemptionReason ? _self.taxExemptionReason : taxExemptionReason // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,phone: null == phone ? _self.phone : phone // ignore: cast_nullable_to_non_nullable
as String,reference: null == reference ? _self.reference : reference // ignore: cast_nullable_to_non_nullable
as String,orderReference: null == orderReference ? _self.orderReference : orderReference // ignore: cast_nullable_to_non_nullable
as String,endpointId: null == endpointId ? _self.endpointId : endpointId // ignore: cast_nullable_to_non_nullable
as String,endpointScheme: null == endpointScheme ? _self.endpointScheme : endpointScheme // ignore: cast_nullable_to_non_nullable
as String,subdivision: null == subdivision ? _self.subdivision : subdivision // ignore: cast_nullable_to_non_nullable
as String,taxRepresentative: freezed == taxRepresentative ? _self.taxRepresentative : taxRepresentative // ignore: cast_nullable_to_non_nullable
as TaxRepresentative?,
  ));
}


}

/// @nodoc
mixin _$SettledSource {

 String get invoiceId; String get number; String? get period; InvoiceKind get kind; int get totalCents; List<InvoiceLine> get lines;
/// Create a copy of SettledSource
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SettledSourceCopyWith<SettledSource> get copyWith => _$SettledSourceCopyWithImpl<SettledSource>(this as SettledSource, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as SettledSource;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SettledSource&&(identical(other.invoiceId, _this.invoiceId) || other.invoiceId == _this.invoiceId)&&(identical(other.number, _this.number) || other.number == _this.number)&&(identical(other.period, _this.period) || other.period == _this.period)&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.totalCents, _this.totalCents) || other.totalCents == _this.totalCents)&&const DeepCollectionEquality().equals(other.lines, _this.lines));
}


@override
int get hashCode {
  final _this = this as SettledSource;
  return Object.hash(runtimeType,_this.invoiceId,_this.number,_this.period,_this.kind,_this.totalCents,const DeepCollectionEquality().hash(_this.lines));
}

@override
String toString() {
  final _this = this as SettledSource;
  return 'SettledSource(invoiceId: ${_this.invoiceId}, number: ${_this.number}, period: ${_this.period}, kind: ${_this.kind}, totalCents: ${_this.totalCents}, lines: ${_this.lines})';
}


}

/// @nodoc
abstract mixin class $SettledSourceCopyWith<$Res>  {
  factory $SettledSourceCopyWith(SettledSource value, $Res Function(SettledSource) _then) = _$SettledSourceCopyWithImpl;
@useResult
$Res call({
 String invoiceId, String number, String? period, InvoiceKind kind, int totalCents, List<InvoiceLine> lines
});




}
/// @nodoc
class _$SettledSourceCopyWithImpl<$Res>
    implements $SettledSourceCopyWith<$Res> {
  _$SettledSourceCopyWithImpl(this._self, this._then);

  final SettledSource _self;
  final $Res Function(SettledSource) _then;

/// Create a copy of SettledSource
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? invoiceId = null,Object? number = null,Object? period = freezed,Object? kind = null,Object? totalCents = null,Object? lines = null,}) {
  return _then(SettledSource(
invoiceId: null == invoiceId ? _self.invoiceId : invoiceId // ignore: cast_nullable_to_non_nullable
as String,number: null == number ? _self.number : number // ignore: cast_nullable_to_non_nullable
as String,period: freezed == period ? _self.period : period // ignore: cast_nullable_to_non_nullable
as String?,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as InvoiceKind,totalCents: null == totalCents ? _self.totalCents : totalCents // ignore: cast_nullable_to_non_nullable
as int,lines: null == lines ? _self.lines : lines // ignore: cast_nullable_to_non_nullable
as List<InvoiceLine>,
  ));
}

}


/// Adds pattern-matching-related methods to [SettledSource].
extension SettledSourcePatterns on SettledSource {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SettledSource value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SettledSource() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SettledSource value)  $default,){
final _that = this;
switch (_that) {
case _SettledSource():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SettledSource value)?  $default,){
final _that = this;
switch (_that) {
case _SettledSource() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String invoiceId,  String number,  String? period,  InvoiceKind kind,  int totalCents,  List<InvoiceLine> lines)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SettledSource() when $default != null:
return $default(_that.invoiceId,_that.number,_that.period,_that.kind,_that.totalCents,_that.lines);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String invoiceId,  String number,  String? period,  InvoiceKind kind,  int totalCents,  List<InvoiceLine> lines)  $default,) {final _that = this;
switch (_that) {
case _SettledSource():
return $default(_that.invoiceId,_that.number,_that.period,_that.kind,_that.totalCents,_that.lines);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String invoiceId,  String number,  String? period,  InvoiceKind kind,  int totalCents,  List<InvoiceLine> lines)?  $default,) {final _that = this;
switch (_that) {
case _SettledSource() when $default != null:
return $default(_that.invoiceId,_that.number,_that.period,_that.kind,_that.totalCents,_that.lines);case _:
  return null;

}
}

}

/// @nodoc


class _SettledSource implements SettledSource {
  const _SettledSource({required this.invoiceId, required this.number, this.period, this.kind = InvoiceKind.full, required this.totalCents,  List<InvoiceLine> lines = const []}): _lines = lines;
  

@override final  String invoiceId;
@override final  String number;
@override final  String? period;
@override@JsonKey() final  InvoiceKind kind;
@override final  int totalCents;
 final  List<InvoiceLine> _lines;
@override@JsonKey() List<InvoiceLine> get lines {
  if (_lines is EqualUnmodifiableListView) return _lines;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_lines);
}


/// Create a copy of SettledSource
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SettledSourceCopyWith<_SettledSource> get copyWith => __$SettledSourceCopyWithImpl<_SettledSource>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SettledSource&&(identical(other.invoiceId, invoiceId) || other.invoiceId == invoiceId)&&(identical(other.number, number) || other.number == number)&&(identical(other.period, period) || other.period == period)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.totalCents, totalCents) || other.totalCents == totalCents)&&const DeepCollectionEquality().equals(other.lines, _lines));
}


@override
int get hashCode {
    return Object.hash(runtimeType,invoiceId,number,period,kind,totalCents,const DeepCollectionEquality().hash(_lines));
}

@override
String toString() {
    return 'SettledSource(invoiceId: $invoiceId, number: $number, period: $period, kind: $kind, totalCents: $totalCents, lines: $lines)';
}


}

/// @nodoc
abstract mixin class _$SettledSourceCopyWith<$Res> implements $SettledSourceCopyWith<$Res> {
  factory _$SettledSourceCopyWith(_SettledSource value, $Res Function(_SettledSource) _then) = __$SettledSourceCopyWithImpl;
@override @useResult
$Res call({
 String invoiceId, String number, String? period, InvoiceKind kind, int totalCents, List<InvoiceLine> lines
});




}
/// @nodoc
class __$SettledSourceCopyWithImpl<$Res>
    implements _$SettledSourceCopyWith<$Res> {
  __$SettledSourceCopyWithImpl(this._self, this._then);

  final _SettledSource _self;
  final $Res Function(_SettledSource) _then;

/// Create a copy of SettledSource
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? invoiceId = null,Object? number = null,Object? period = freezed,Object? kind = null,Object? totalCents = null,Object? lines = null,}) {
  return _then(_SettledSource(
invoiceId: null == invoiceId ? _self.invoiceId : invoiceId // ignore: cast_nullable_to_non_nullable
as String,number: null == number ? _self.number : number // ignore: cast_nullable_to_non_nullable
as String,period: freezed == period ? _self.period : period // ignore: cast_nullable_to_non_nullable
as String?,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as InvoiceKind,totalCents: null == totalCents ? _self.totalCents : totalCents // ignore: cast_nullable_to_non_nullable
as int,lines: null == lines ? _self._lines : lines // ignore: cast_nullable_to_non_nullable
as List<InvoiceLine>,
  ));
}


}

/// @nodoc
mixin _$Invoice {

 String get id; String get workspaceId; String get memberId; String get number; DateTime get issuedAt; String? get period; String get title; List<InvoiceLine> get lines; int get totalCents; String get currency; String get memberName; String get memberAddress; String get workspaceName; String get workspaceAddress; String get issuerName; String? get issuerMemberId; String get signature; DateTime? get voidedAt; String get voidedByName; String? get replacesInvoiceId; String get replacesNumber;/// #4558 -- `standalone` for an invoice issued line by line, `monthly` for the month's; and on a credit note, the invoice it credits.
 String get source; String? get creditOfInvoiceId; bool get detailed; List<InvoiceDetailEntry> get detailLedger; List<InvoiceAttendance> get attendance; InvoiceParty? get sellerParty; InvoiceParty? get buyerParty;/// #2440 — RD 1619/2012 art. 15: why a Spanish seller corrected a
/// document (R1-R5), frozen with the parties; empty elsewhere.
 String get correctionReason; List<InvoiceVatTotal> get vatTotals;/// #802 (0142) — what this document charges for: the subscription of
/// a month still to come, what a finished month actually cost, a
/// regrouping of several, or the historical whole month. Every
/// pre-0142 row reads [InvoiceKind.full], which is what it is.
 InvoiceKind get kind;/// #804 — the settlement that now carries this invoice's balance.
/// The document itself is untouched: it stays exactly as issued and
/// simply stops being separately owed.
 String? get settledByInvoiceId;/// #804 — on a settlement, what it consolidated.
 List<SettledSource> get settles;/// #1913 (0331) — the due date frozen at issue, read from
/// `invoice_maturities`. Null when the server recorded none (an
/// invoice issued before 0331): the app then falls back to the
/// workspace's current term, the way such documents always printed.
 DateTime? get dueOn; Map<String, List<LineTrack>> get lineTracks;/// #1913 — on what basis [dueOn] was frozen: `document_term`,
/// `default_term` (the unagreed default; needs review) or `unknown`.
 String? get maturityBasis;/// #1916 (0349) — the legal clauses and facts frozen at issue, raw.
/// Null on an invoice issued before 0349: legacy, evidence unknown.
/// Read it through [legalClauses].
 Map<String, Object?>? get legalSnapshot;/// #3850 (0753), #3852 (0768) -- the language, its `fr_CH` pair and the paper (`A4` | `Letter`) frozen at issue; null before them or on a draft (A4). #3853 (0772) -- whether a stored original is kept: false before it.
 String? get documentLanguage; String? get formatLocale; String? get paper; bool get keepsOriginal;/// How it will be paid, a word of the server's payment methods written at issue, outside the signed content; '' when none is known.
 String get paymentMethod;/// #992 — the server's stamp on this row.
 SystemColumns get system;
/// Create a copy of Invoice
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InvoiceCopyWith<Invoice> get copyWith => _$InvoiceCopyWithImpl<Invoice>(this as Invoice, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as Invoice;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Invoice&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.workspaceId, _this.workspaceId) || other.workspaceId == _this.workspaceId)&&(identical(other.memberId, _this.memberId) || other.memberId == _this.memberId)&&(identical(other.number, _this.number) || other.number == _this.number)&&(identical(other.issuedAt, _this.issuedAt) || other.issuedAt == _this.issuedAt)&&(identical(other.period, _this.period) || other.period == _this.period)&&(identical(other.title, _this.title) || other.title == _this.title)&&const DeepCollectionEquality().equals(other.lines, _this.lines)&&(identical(other.totalCents, _this.totalCents) || other.totalCents == _this.totalCents)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.memberName, _this.memberName) || other.memberName == _this.memberName)&&(identical(other.memberAddress, _this.memberAddress) || other.memberAddress == _this.memberAddress)&&(identical(other.workspaceName, _this.workspaceName) || other.workspaceName == _this.workspaceName)&&(identical(other.workspaceAddress, _this.workspaceAddress) || other.workspaceAddress == _this.workspaceAddress)&&(identical(other.issuerName, _this.issuerName) || other.issuerName == _this.issuerName)&&(identical(other.issuerMemberId, _this.issuerMemberId) || other.issuerMemberId == _this.issuerMemberId)&&(identical(other.signature, _this.signature) || other.signature == _this.signature)&&(identical(other.voidedAt, _this.voidedAt) || other.voidedAt == _this.voidedAt)&&(identical(other.voidedByName, _this.voidedByName) || other.voidedByName == _this.voidedByName)&&(identical(other.replacesInvoiceId, _this.replacesInvoiceId) || other.replacesInvoiceId == _this.replacesInvoiceId)&&(identical(other.replacesNumber, _this.replacesNumber) || other.replacesNumber == _this.replacesNumber)&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.creditOfInvoiceId, _this.creditOfInvoiceId) || other.creditOfInvoiceId == _this.creditOfInvoiceId)&&(identical(other.detailed, _this.detailed) || other.detailed == _this.detailed)&&const DeepCollectionEquality().equals(other.detailLedger, _this.detailLedger)&&const DeepCollectionEquality().equals(other.attendance, _this.attendance)&&(identical(other.sellerParty, _this.sellerParty) || other.sellerParty == _this.sellerParty)&&(identical(other.buyerParty, _this.buyerParty) || other.buyerParty == _this.buyerParty)&&(identical(other.correctionReason, _this.correctionReason) || other.correctionReason == _this.correctionReason)&&const DeepCollectionEquality().equals(other.vatTotals, _this.vatTotals)&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.settledByInvoiceId, _this.settledByInvoiceId) || other.settledByInvoiceId == _this.settledByInvoiceId)&&const DeepCollectionEquality().equals(other.settles, _this.settles)&&(identical(other.dueOn, _this.dueOn) || other.dueOn == _this.dueOn)&&const DeepCollectionEquality().equals(other.lineTracks, _this.lineTracks)&&(identical(other.maturityBasis, _this.maturityBasis) || other.maturityBasis == _this.maturityBasis)&&const DeepCollectionEquality().equals(other.legalSnapshot, _this.legalSnapshot)&&(identical(other.documentLanguage, _this.documentLanguage) || other.documentLanguage == _this.documentLanguage)&&(identical(other.formatLocale, _this.formatLocale) || other.formatLocale == _this.formatLocale)&&(identical(other.paper, _this.paper) || other.paper == _this.paper)&&(identical(other.keepsOriginal, _this.keepsOriginal) || other.keepsOriginal == _this.keepsOriginal)&&(identical(other.paymentMethod, _this.paymentMethod) || other.paymentMethod == _this.paymentMethod)&&(identical(other.system, _this.system) || other.system == _this.system));
}


@override
int get hashCode {
  final _this = this as Invoice;
  return Object.hashAll([runtimeType,_this.id,_this.workspaceId,_this.memberId,_this.number,_this.issuedAt,_this.period,_this.title,const DeepCollectionEquality().hash(_this.lines),_this.totalCents,_this.currency,_this.memberName,_this.memberAddress,_this.workspaceName,_this.workspaceAddress,_this.issuerName,_this.issuerMemberId,_this.signature,_this.voidedAt,_this.voidedByName,_this.replacesInvoiceId,_this.replacesNumber,_this.source,_this.creditOfInvoiceId,_this.detailed,const DeepCollectionEquality().hash(_this.detailLedger),const DeepCollectionEquality().hash(_this.attendance),_this.sellerParty,_this.buyerParty,_this.correctionReason,const DeepCollectionEquality().hash(_this.vatTotals),_this.kind,_this.settledByInvoiceId,const DeepCollectionEquality().hash(_this.settles),_this.dueOn,const DeepCollectionEquality().hash(_this.lineTracks),_this.maturityBasis,const DeepCollectionEquality().hash(_this.legalSnapshot),_this.documentLanguage,_this.formatLocale,_this.paper,_this.keepsOriginal,_this.paymentMethod,_this.system]);
}

@override
String toString() {
  final _this = this as Invoice;
  return 'Invoice(id: ${_this.id}, workspaceId: ${_this.workspaceId}, memberId: ${_this.memberId}, number: ${_this.number}, issuedAt: ${_this.issuedAt}, period: ${_this.period}, title: ${_this.title}, lines: ${_this.lines}, totalCents: ${_this.totalCents}, currency: ${_this.currency}, memberName: ${_this.memberName}, memberAddress: ${_this.memberAddress}, workspaceName: ${_this.workspaceName}, workspaceAddress: ${_this.workspaceAddress}, issuerName: ${_this.issuerName}, issuerMemberId: ${_this.issuerMemberId}, signature: ${_this.signature}, voidedAt: ${_this.voidedAt}, voidedByName: ${_this.voidedByName}, replacesInvoiceId: ${_this.replacesInvoiceId}, replacesNumber: ${_this.replacesNumber}, source: ${_this.source}, creditOfInvoiceId: ${_this.creditOfInvoiceId}, detailed: ${_this.detailed}, detailLedger: ${_this.detailLedger}, attendance: ${_this.attendance}, sellerParty: ${_this.sellerParty}, buyerParty: ${_this.buyerParty}, correctionReason: ${_this.correctionReason}, vatTotals: ${_this.vatTotals}, kind: ${_this.kind}, settledByInvoiceId: ${_this.settledByInvoiceId}, settles: ${_this.settles}, dueOn: ${_this.dueOn}, lineTracks: ${_this.lineTracks}, maturityBasis: ${_this.maturityBasis}, legalSnapshot: ${_this.legalSnapshot}, documentLanguage: ${_this.documentLanguage}, formatLocale: ${_this.formatLocale}, paper: ${_this.paper}, keepsOriginal: ${_this.keepsOriginal}, paymentMethod: ${_this.paymentMethod}, system: ${_this.system})';
}


}

/// @nodoc
abstract mixin class $InvoiceCopyWith<$Res>  {
  factory $InvoiceCopyWith(Invoice value, $Res Function(Invoice) _then) = _$InvoiceCopyWithImpl;
@useResult
$Res call({
 String id, String workspaceId, String memberId, String number, DateTime issuedAt, String? period, String title, List<InvoiceLine> lines, int totalCents, String currency, String memberName, String memberAddress, String workspaceName, String workspaceAddress, String issuerName, String? issuerMemberId, String signature, DateTime? voidedAt, String voidedByName, String? replacesInvoiceId, String replacesNumber, String source, String? creditOfInvoiceId, bool detailed, List<InvoiceDetailEntry> detailLedger, List<InvoiceAttendance> attendance, InvoiceParty? sellerParty, InvoiceParty? buyerParty, String correctionReason, List<InvoiceVatTotal> vatTotals, InvoiceKind kind, String? settledByInvoiceId, List<SettledSource> settles, DateTime? dueOn, Map<String, List<LineTrack>> lineTracks, String? maturityBasis, Map<String, Object?>? legalSnapshot, String? documentLanguage, String? formatLocale, String? paper, bool keepsOriginal, String paymentMethod, SystemColumns system
});


$InvoicePartyCopyWith<$Res>? get sellerParty;$InvoicePartyCopyWith<$Res>? get buyerParty;

}
/// @nodoc
class _$InvoiceCopyWithImpl<$Res>
    implements $InvoiceCopyWith<$Res> {
  _$InvoiceCopyWithImpl(this._self, this._then);

  final Invoice _self;
  final $Res Function(Invoice) _then;

/// Create a copy of Invoice
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? workspaceId = null,Object? memberId = null,Object? number = null,Object? issuedAt = null,Object? period = freezed,Object? title = null,Object? lines = null,Object? totalCents = null,Object? currency = null,Object? memberName = null,Object? memberAddress = null,Object? workspaceName = null,Object? workspaceAddress = null,Object? issuerName = null,Object? issuerMemberId = freezed,Object? signature = null,Object? voidedAt = freezed,Object? voidedByName = null,Object? replacesInvoiceId = freezed,Object? replacesNumber = null,Object? source = null,Object? creditOfInvoiceId = freezed,Object? detailed = null,Object? detailLedger = null,Object? attendance = null,Object? sellerParty = freezed,Object? buyerParty = freezed,Object? correctionReason = null,Object? vatTotals = null,Object? kind = null,Object? settledByInvoiceId = freezed,Object? settles = null,Object? dueOn = freezed,Object? lineTracks = null,Object? maturityBasis = freezed,Object? legalSnapshot = freezed,Object? documentLanguage = freezed,Object? formatLocale = freezed,Object? paper = freezed,Object? keepsOriginal = null,Object? paymentMethod = null,Object? system = null,}) {
  return _then(Invoice(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,workspaceId: null == workspaceId ? _self.workspaceId : workspaceId // ignore: cast_nullable_to_non_nullable
as String,memberId: null == memberId ? _self.memberId : memberId // ignore: cast_nullable_to_non_nullable
as String,number: null == number ? _self.number : number // ignore: cast_nullable_to_non_nullable
as String,issuedAt: null == issuedAt ? _self.issuedAt : issuedAt // ignore: cast_nullable_to_non_nullable
as DateTime,period: freezed == period ? _self.period : period // ignore: cast_nullable_to_non_nullable
as String?,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,lines: null == lines ? _self.lines : lines // ignore: cast_nullable_to_non_nullable
as List<InvoiceLine>,totalCents: null == totalCents ? _self.totalCents : totalCents // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,memberName: null == memberName ? _self.memberName : memberName // ignore: cast_nullable_to_non_nullable
as String,memberAddress: null == memberAddress ? _self.memberAddress : memberAddress // ignore: cast_nullable_to_non_nullable
as String,workspaceName: null == workspaceName ? _self.workspaceName : workspaceName // ignore: cast_nullable_to_non_nullable
as String,workspaceAddress: null == workspaceAddress ? _self.workspaceAddress : workspaceAddress // ignore: cast_nullable_to_non_nullable
as String,issuerName: null == issuerName ? _self.issuerName : issuerName // ignore: cast_nullable_to_non_nullable
as String,issuerMemberId: freezed == issuerMemberId ? _self.issuerMemberId : issuerMemberId // ignore: cast_nullable_to_non_nullable
as String?,signature: null == signature ? _self.signature : signature // ignore: cast_nullable_to_non_nullable
as String,voidedAt: freezed == voidedAt ? _self.voidedAt : voidedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,voidedByName: null == voidedByName ? _self.voidedByName : voidedByName // ignore: cast_nullable_to_non_nullable
as String,replacesInvoiceId: freezed == replacesInvoiceId ? _self.replacesInvoiceId : replacesInvoiceId // ignore: cast_nullable_to_non_nullable
as String?,replacesNumber: null == replacesNumber ? _self.replacesNumber : replacesNumber // ignore: cast_nullable_to_non_nullable
as String,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String,creditOfInvoiceId: freezed == creditOfInvoiceId ? _self.creditOfInvoiceId : creditOfInvoiceId // ignore: cast_nullable_to_non_nullable
as String?,detailed: null == detailed ? _self.detailed : detailed // ignore: cast_nullable_to_non_nullable
as bool,detailLedger: null == detailLedger ? _self.detailLedger : detailLedger // ignore: cast_nullable_to_non_nullable
as List<InvoiceDetailEntry>,attendance: null == attendance ? _self.attendance : attendance // ignore: cast_nullable_to_non_nullable
as List<InvoiceAttendance>,sellerParty: freezed == sellerParty ? _self.sellerParty : sellerParty // ignore: cast_nullable_to_non_nullable
as InvoiceParty?,buyerParty: freezed == buyerParty ? _self.buyerParty : buyerParty // ignore: cast_nullable_to_non_nullable
as InvoiceParty?,correctionReason: null == correctionReason ? _self.correctionReason : correctionReason // ignore: cast_nullable_to_non_nullable
as String,vatTotals: null == vatTotals ? _self.vatTotals : vatTotals // ignore: cast_nullable_to_non_nullable
as List<InvoiceVatTotal>,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as InvoiceKind,settledByInvoiceId: freezed == settledByInvoiceId ? _self.settledByInvoiceId : settledByInvoiceId // ignore: cast_nullable_to_non_nullable
as String?,settles: null == settles ? _self.settles : settles // ignore: cast_nullable_to_non_nullable
as List<SettledSource>,dueOn: freezed == dueOn ? _self.dueOn : dueOn // ignore: cast_nullable_to_non_nullable
as DateTime?,lineTracks: null == lineTracks ? _self.lineTracks : lineTracks // ignore: cast_nullable_to_non_nullable
as Map<String, List<LineTrack>>,maturityBasis: freezed == maturityBasis ? _self.maturityBasis : maturityBasis // ignore: cast_nullable_to_non_nullable
as String?,legalSnapshot: freezed == legalSnapshot ? _self.legalSnapshot : legalSnapshot // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>?,documentLanguage: freezed == documentLanguage ? _self.documentLanguage : documentLanguage // ignore: cast_nullable_to_non_nullable
as String?,formatLocale: freezed == formatLocale ? _self.formatLocale : formatLocale // ignore: cast_nullable_to_non_nullable
as String?,paper: freezed == paper ? _self.paper : paper // ignore: cast_nullable_to_non_nullable
as String?,keepsOriginal: null == keepsOriginal ? _self.keepsOriginal : keepsOriginal // ignore: cast_nullable_to_non_nullable
as bool,paymentMethod: null == paymentMethod ? _self.paymentMethod : paymentMethod // ignore: cast_nullable_to_non_nullable
as String,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}
/// Create a copy of Invoice
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$InvoicePartyCopyWith<$Res>? get sellerParty {
    if (_self.sellerParty == null) {
    return null;
  }

  return $InvoicePartyCopyWith<$Res>(_self.sellerParty!, (value) {
    return _then(_self.copyWith(sellerParty: value));
  });
}/// Create a copy of Invoice
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$InvoicePartyCopyWith<$Res>? get buyerParty {
    if (_self.buyerParty == null) {
    return null;
  }

  return $InvoicePartyCopyWith<$Res>(_self.buyerParty!, (value) {
    return _then(_self.copyWith(buyerParty: value));
  });
}
}


/// Adds pattern-matching-related methods to [Invoice].
extension InvoicePatterns on Invoice {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Invoice value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Invoice() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Invoice value)  $default,){
final _that = this;
switch (_that) {
case _Invoice():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Invoice value)?  $default,){
final _that = this;
switch (_that) {
case _Invoice() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String workspaceId,  String memberId,  String number,  DateTime issuedAt,  String? period,  String title,  List<InvoiceLine> lines,  int totalCents,  String currency,  String memberName,  String memberAddress,  String workspaceName,  String workspaceAddress,  String issuerName,  String? issuerMemberId,  String signature,  DateTime? voidedAt,  String voidedByName,  String? replacesInvoiceId,  String replacesNumber,  String source,  String? creditOfInvoiceId,  bool detailed,  List<InvoiceDetailEntry> detailLedger,  List<InvoiceAttendance> attendance,  InvoiceParty? sellerParty,  InvoiceParty? buyerParty,  String correctionReason,  List<InvoiceVatTotal> vatTotals,  InvoiceKind kind,  String? settledByInvoiceId,  List<SettledSource> settles,  DateTime? dueOn,  Map<String, List<LineTrack>> lineTracks,  String? maturityBasis,  Map<String, Object?>? legalSnapshot,  String? documentLanguage,  String? formatLocale,  String? paper,  bool keepsOriginal,  String paymentMethod,  SystemColumns system)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Invoice() when $default != null:
return $default(_that.id,_that.workspaceId,_that.memberId,_that.number,_that.issuedAt,_that.period,_that.title,_that.lines,_that.totalCents,_that.currency,_that.memberName,_that.memberAddress,_that.workspaceName,_that.workspaceAddress,_that.issuerName,_that.issuerMemberId,_that.signature,_that.voidedAt,_that.voidedByName,_that.replacesInvoiceId,_that.replacesNumber,_that.source,_that.creditOfInvoiceId,_that.detailed,_that.detailLedger,_that.attendance,_that.sellerParty,_that.buyerParty,_that.correctionReason,_that.vatTotals,_that.kind,_that.settledByInvoiceId,_that.settles,_that.dueOn,_that.lineTracks,_that.maturityBasis,_that.legalSnapshot,_that.documentLanguage,_that.formatLocale,_that.paper,_that.keepsOriginal,_that.paymentMethod,_that.system);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String workspaceId,  String memberId,  String number,  DateTime issuedAt,  String? period,  String title,  List<InvoiceLine> lines,  int totalCents,  String currency,  String memberName,  String memberAddress,  String workspaceName,  String workspaceAddress,  String issuerName,  String? issuerMemberId,  String signature,  DateTime? voidedAt,  String voidedByName,  String? replacesInvoiceId,  String replacesNumber,  String source,  String? creditOfInvoiceId,  bool detailed,  List<InvoiceDetailEntry> detailLedger,  List<InvoiceAttendance> attendance,  InvoiceParty? sellerParty,  InvoiceParty? buyerParty,  String correctionReason,  List<InvoiceVatTotal> vatTotals,  InvoiceKind kind,  String? settledByInvoiceId,  List<SettledSource> settles,  DateTime? dueOn,  Map<String, List<LineTrack>> lineTracks,  String? maturityBasis,  Map<String, Object?>? legalSnapshot,  String? documentLanguage,  String? formatLocale,  String? paper,  bool keepsOriginal,  String paymentMethod,  SystemColumns system)  $default,) {final _that = this;
switch (_that) {
case _Invoice():
return $default(_that.id,_that.workspaceId,_that.memberId,_that.number,_that.issuedAt,_that.period,_that.title,_that.lines,_that.totalCents,_that.currency,_that.memberName,_that.memberAddress,_that.workspaceName,_that.workspaceAddress,_that.issuerName,_that.issuerMemberId,_that.signature,_that.voidedAt,_that.voidedByName,_that.replacesInvoiceId,_that.replacesNumber,_that.source,_that.creditOfInvoiceId,_that.detailed,_that.detailLedger,_that.attendance,_that.sellerParty,_that.buyerParty,_that.correctionReason,_that.vatTotals,_that.kind,_that.settledByInvoiceId,_that.settles,_that.dueOn,_that.lineTracks,_that.maturityBasis,_that.legalSnapshot,_that.documentLanguage,_that.formatLocale,_that.paper,_that.keepsOriginal,_that.paymentMethod,_that.system);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String workspaceId,  String memberId,  String number,  DateTime issuedAt,  String? period,  String title,  List<InvoiceLine> lines,  int totalCents,  String currency,  String memberName,  String memberAddress,  String workspaceName,  String workspaceAddress,  String issuerName,  String? issuerMemberId,  String signature,  DateTime? voidedAt,  String voidedByName,  String? replacesInvoiceId,  String replacesNumber,  String source,  String? creditOfInvoiceId,  bool detailed,  List<InvoiceDetailEntry> detailLedger,  List<InvoiceAttendance> attendance,  InvoiceParty? sellerParty,  InvoiceParty? buyerParty,  String correctionReason,  List<InvoiceVatTotal> vatTotals,  InvoiceKind kind,  String? settledByInvoiceId,  List<SettledSource> settles,  DateTime? dueOn,  Map<String, List<LineTrack>> lineTracks,  String? maturityBasis,  Map<String, Object?>? legalSnapshot,  String? documentLanguage,  String? formatLocale,  String? paper,  bool keepsOriginal,  String paymentMethod,  SystemColumns system)?  $default,) {final _that = this;
switch (_that) {
case _Invoice() when $default != null:
return $default(_that.id,_that.workspaceId,_that.memberId,_that.number,_that.issuedAt,_that.period,_that.title,_that.lines,_that.totalCents,_that.currency,_that.memberName,_that.memberAddress,_that.workspaceName,_that.workspaceAddress,_that.issuerName,_that.issuerMemberId,_that.signature,_that.voidedAt,_that.voidedByName,_that.replacesInvoiceId,_that.replacesNumber,_that.source,_that.creditOfInvoiceId,_that.detailed,_that.detailLedger,_that.attendance,_that.sellerParty,_that.buyerParty,_that.correctionReason,_that.vatTotals,_that.kind,_that.settledByInvoiceId,_that.settles,_that.dueOn,_that.lineTracks,_that.maturityBasis,_that.legalSnapshot,_that.documentLanguage,_that.formatLocale,_that.paper,_that.keepsOriginal,_that.paymentMethod,_that.system);case _:
  return null;

}
}

}

/// @nodoc


class _Invoice extends Invoice {
  const _Invoice({required this.id, required this.workspaceId, required this.memberId, required this.number, required this.issuedAt, this.period, required this.title, required  List<InvoiceLine> lines, required this.totalCents, required this.currency, required this.memberName, required this.memberAddress, required this.workspaceName, required this.workspaceAddress, required this.issuerName, this.issuerMemberId, required this.signature, this.voidedAt, this.voidedByName = '', this.replacesInvoiceId, this.replacesNumber = '', this.source = 'monthly', this.creditOfInvoiceId, this.detailed = false,  List<InvoiceDetailEntry> detailLedger = const [],  List<InvoiceAttendance> attendance = const [], this.sellerParty, this.buyerParty, this.correctionReason = '',  List<InvoiceVatTotal> vatTotals = const [], this.kind = InvoiceKind.full, this.settledByInvoiceId,  List<SettledSource> settles = const [], this.dueOn,  Map<String, List<LineTrack>> lineTracks = const <String, List<LineTrack>>{}, this.maturityBasis,  Map<String, Object?>? legalSnapshot, this.documentLanguage, this.formatLocale, this.paper, this.keepsOriginal = false, this.paymentMethod = '', this.system = SystemColumns.none}): _lines = lines,_detailLedger = detailLedger,_attendance = attendance,_vatTotals = vatTotals,_settles = settles,_lineTracks = lineTracks,_legalSnapshot = legalSnapshot,super._();
  

@override final  String id;
@override final  String workspaceId;
@override final  String memberId;
@override final  String number;
@override final  DateTime issuedAt;
@override final  String? period;
@override final  String title;
 final  List<InvoiceLine> _lines;
@override List<InvoiceLine> get lines {
  if (_lines is EqualUnmodifiableListView) return _lines;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_lines);
}

@override final  int totalCents;
@override final  String currency;
@override final  String memberName;
@override final  String memberAddress;
@override final  String workspaceName;
@override final  String workspaceAddress;
@override final  String issuerName;
@override final  String? issuerMemberId;
@override final  String signature;
@override final  DateTime? voidedAt;
@override@JsonKey() final  String voidedByName;
@override final  String? replacesInvoiceId;
@override@JsonKey() final  String replacesNumber;
/// #4558 -- `standalone` for an invoice issued line by line, `monthly` for the month's; and on a credit note, the invoice it credits.
@override@JsonKey() final  String source;
@override final  String? creditOfInvoiceId;
@override@JsonKey() final  bool detailed;
 final  List<InvoiceDetailEntry> _detailLedger;
@override@JsonKey() List<InvoiceDetailEntry> get detailLedger {
  if (_detailLedger is EqualUnmodifiableListView) return _detailLedger;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_detailLedger);
}

 final  List<InvoiceAttendance> _attendance;
@override@JsonKey() List<InvoiceAttendance> get attendance {
  if (_attendance is EqualUnmodifiableListView) return _attendance;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_attendance);
}

@override final  InvoiceParty? sellerParty;
@override final  InvoiceParty? buyerParty;
/// #2440 — RD 1619/2012 art. 15: why a Spanish seller corrected a
/// document (R1-R5), frozen with the parties; empty elsewhere.
@override@JsonKey() final  String correctionReason;
 final  List<InvoiceVatTotal> _vatTotals;
@override@JsonKey() List<InvoiceVatTotal> get vatTotals {
  if (_vatTotals is EqualUnmodifiableListView) return _vatTotals;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_vatTotals);
}

/// #802 (0142) — what this document charges for: the subscription of
/// a month still to come, what a finished month actually cost, a
/// regrouping of several, or the historical whole month. Every
/// pre-0142 row reads [InvoiceKind.full], which is what it is.
@override@JsonKey() final  InvoiceKind kind;
/// #804 — the settlement that now carries this invoice's balance.
/// The document itself is untouched: it stays exactly as issued and
/// simply stops being separately owed.
@override final  String? settledByInvoiceId;
/// #804 — on a settlement, what it consolidated.
 final  List<SettledSource> _settles;
/// #804 — on a settlement, what it consolidated.
@override@JsonKey() List<SettledSource> get settles {
  if (_settles is EqualUnmodifiableListView) return _settles;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_settles);
}

/// #1913 (0331) — the due date frozen at issue, read from
/// `invoice_maturities`. Null when the server recorded none (an
/// invoice issued before 0331): the app then falls back to the
/// workspace's current term, the way such documents always printed.
@override final  DateTime? dueOn;
 final  Map<String, List<LineTrack>> _lineTracks;
@override@JsonKey() Map<String, List<LineTrack>> get lineTracks {
  if (_lineTracks is EqualUnmodifiableMapView) return _lineTracks;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_lineTracks);
}

/// #1913 — on what basis [dueOn] was frozen: `document_term`,
/// `default_term` (the unagreed default; needs review) or `unknown`.
@override final  String? maturityBasis;
/// #1916 (0349) — the legal clauses and facts frozen at issue, raw.
/// Null on an invoice issued before 0349: legacy, evidence unknown.
/// Read it through [legalClauses].
 final  Map<String, Object?>? _legalSnapshot;
/// #1916 (0349) — the legal clauses and facts frozen at issue, raw.
/// Null on an invoice issued before 0349: legacy, evidence unknown.
/// Read it through [legalClauses].
@override Map<String, Object?>? get legalSnapshot {
  final value = _legalSnapshot;
  if (value == null) return null;
  if (_legalSnapshot is EqualUnmodifiableMapView) return _legalSnapshot;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

/// #3850 (0753), #3852 (0768) -- the language, its `fr_CH` pair and the paper (`A4` | `Letter`) frozen at issue; null before them or on a draft (A4). #3853 (0772) -- whether a stored original is kept: false before it.
@override final  String? documentLanguage;
@override final  String? formatLocale;
@override final  String? paper;
@override@JsonKey() final  bool keepsOriginal;
/// How it will be paid, a word of the server's payment methods written at issue, outside the signed content; '' when none is known.
@override@JsonKey() final  String paymentMethod;
/// #992 — the server's stamp on this row.
@override@JsonKey() final  SystemColumns system;

/// Create a copy of Invoice
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InvoiceCopyWith<_Invoice> get copyWith => __$InvoiceCopyWithImpl<_Invoice>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Invoice&&(identical(other.id, id) || other.id == id)&&(identical(other.workspaceId, workspaceId) || other.workspaceId == workspaceId)&&(identical(other.memberId, memberId) || other.memberId == memberId)&&(identical(other.number, number) || other.number == number)&&(identical(other.issuedAt, issuedAt) || other.issuedAt == issuedAt)&&(identical(other.period, period) || other.period == period)&&(identical(other.title, title) || other.title == title)&&const DeepCollectionEquality().equals(other.lines, _lines)&&(identical(other.totalCents, totalCents) || other.totalCents == totalCents)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.memberName, memberName) || other.memberName == memberName)&&(identical(other.memberAddress, memberAddress) || other.memberAddress == memberAddress)&&(identical(other.workspaceName, workspaceName) || other.workspaceName == workspaceName)&&(identical(other.workspaceAddress, workspaceAddress) || other.workspaceAddress == workspaceAddress)&&(identical(other.issuerName, issuerName) || other.issuerName == issuerName)&&(identical(other.issuerMemberId, issuerMemberId) || other.issuerMemberId == issuerMemberId)&&(identical(other.signature, signature) || other.signature == signature)&&(identical(other.voidedAt, voidedAt) || other.voidedAt == voidedAt)&&(identical(other.voidedByName, voidedByName) || other.voidedByName == voidedByName)&&(identical(other.replacesInvoiceId, replacesInvoiceId) || other.replacesInvoiceId == replacesInvoiceId)&&(identical(other.replacesNumber, replacesNumber) || other.replacesNumber == replacesNumber)&&(identical(other.source, source) || other.source == source)&&(identical(other.creditOfInvoiceId, creditOfInvoiceId) || other.creditOfInvoiceId == creditOfInvoiceId)&&(identical(other.detailed, detailed) || other.detailed == detailed)&&const DeepCollectionEquality().equals(other.detailLedger, _detailLedger)&&const DeepCollectionEquality().equals(other.attendance, _attendance)&&(identical(other.sellerParty, sellerParty) || other.sellerParty == sellerParty)&&(identical(other.buyerParty, buyerParty) || other.buyerParty == buyerParty)&&(identical(other.correctionReason, correctionReason) || other.correctionReason == correctionReason)&&const DeepCollectionEquality().equals(other.vatTotals, _vatTotals)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.settledByInvoiceId, settledByInvoiceId) || other.settledByInvoiceId == settledByInvoiceId)&&const DeepCollectionEquality().equals(other.settles, _settles)&&(identical(other.dueOn, dueOn) || other.dueOn == dueOn)&&const DeepCollectionEquality().equals(other.lineTracks, _lineTracks)&&(identical(other.maturityBasis, maturityBasis) || other.maturityBasis == maturityBasis)&&const DeepCollectionEquality().equals(other.legalSnapshot, _legalSnapshot)&&(identical(other.documentLanguage, documentLanguage) || other.documentLanguage == documentLanguage)&&(identical(other.formatLocale, formatLocale) || other.formatLocale == formatLocale)&&(identical(other.paper, paper) || other.paper == paper)&&(identical(other.keepsOriginal, keepsOriginal) || other.keepsOriginal == keepsOriginal)&&(identical(other.paymentMethod, paymentMethod) || other.paymentMethod == paymentMethod)&&(identical(other.system, system) || other.system == system));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,id,workspaceId,memberId,number,issuedAt,period,title,const DeepCollectionEquality().hash(_lines),totalCents,currency,memberName,memberAddress,workspaceName,workspaceAddress,issuerName,issuerMemberId,signature,voidedAt,voidedByName,replacesInvoiceId,replacesNumber,source,creditOfInvoiceId,detailed,const DeepCollectionEquality().hash(_detailLedger),const DeepCollectionEquality().hash(_attendance),sellerParty,buyerParty,correctionReason,const DeepCollectionEquality().hash(_vatTotals),kind,settledByInvoiceId,const DeepCollectionEquality().hash(_settles),dueOn,const DeepCollectionEquality().hash(_lineTracks),maturityBasis,const DeepCollectionEquality().hash(_legalSnapshot),documentLanguage,formatLocale,paper,keepsOriginal,paymentMethod,system]);
}

@override
String toString() {
    return 'Invoice(id: $id, workspaceId: $workspaceId, memberId: $memberId, number: $number, issuedAt: $issuedAt, period: $period, title: $title, lines: $lines, totalCents: $totalCents, currency: $currency, memberName: $memberName, memberAddress: $memberAddress, workspaceName: $workspaceName, workspaceAddress: $workspaceAddress, issuerName: $issuerName, issuerMemberId: $issuerMemberId, signature: $signature, voidedAt: $voidedAt, voidedByName: $voidedByName, replacesInvoiceId: $replacesInvoiceId, replacesNumber: $replacesNumber, source: $source, creditOfInvoiceId: $creditOfInvoiceId, detailed: $detailed, detailLedger: $detailLedger, attendance: $attendance, sellerParty: $sellerParty, buyerParty: $buyerParty, correctionReason: $correctionReason, vatTotals: $vatTotals, kind: $kind, settledByInvoiceId: $settledByInvoiceId, settles: $settles, dueOn: $dueOn, lineTracks: $lineTracks, maturityBasis: $maturityBasis, legalSnapshot: $legalSnapshot, documentLanguage: $documentLanguage, formatLocale: $formatLocale, paper: $paper, keepsOriginal: $keepsOriginal, paymentMethod: $paymentMethod, system: $system)';
}


}

/// @nodoc
abstract mixin class _$InvoiceCopyWith<$Res> implements $InvoiceCopyWith<$Res> {
  factory _$InvoiceCopyWith(_Invoice value, $Res Function(_Invoice) _then) = __$InvoiceCopyWithImpl;
@override @useResult
$Res call({
 String id, String workspaceId, String memberId, String number, DateTime issuedAt, String? period, String title, List<InvoiceLine> lines, int totalCents, String currency, String memberName, String memberAddress, String workspaceName, String workspaceAddress, String issuerName, String? issuerMemberId, String signature, DateTime? voidedAt, String voidedByName, String? replacesInvoiceId, String replacesNumber, String source, String? creditOfInvoiceId, bool detailed, List<InvoiceDetailEntry> detailLedger, List<InvoiceAttendance> attendance, InvoiceParty? sellerParty, InvoiceParty? buyerParty, String correctionReason, List<InvoiceVatTotal> vatTotals, InvoiceKind kind, String? settledByInvoiceId, List<SettledSource> settles, DateTime? dueOn, Map<String, List<LineTrack>> lineTracks, String? maturityBasis, Map<String, Object?>? legalSnapshot, String? documentLanguage, String? formatLocale, String? paper, bool keepsOriginal, String paymentMethod, SystemColumns system
});


@override $InvoicePartyCopyWith<$Res>? get sellerParty;@override $InvoicePartyCopyWith<$Res>? get buyerParty;

}
/// @nodoc
class __$InvoiceCopyWithImpl<$Res>
    implements _$InvoiceCopyWith<$Res> {
  __$InvoiceCopyWithImpl(this._self, this._then);

  final _Invoice _self;
  final $Res Function(_Invoice) _then;

/// Create a copy of Invoice
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? workspaceId = null,Object? memberId = null,Object? number = null,Object? issuedAt = null,Object? period = freezed,Object? title = null,Object? lines = null,Object? totalCents = null,Object? currency = null,Object? memberName = null,Object? memberAddress = null,Object? workspaceName = null,Object? workspaceAddress = null,Object? issuerName = null,Object? issuerMemberId = freezed,Object? signature = null,Object? voidedAt = freezed,Object? voidedByName = null,Object? replacesInvoiceId = freezed,Object? replacesNumber = null,Object? source = null,Object? creditOfInvoiceId = freezed,Object? detailed = null,Object? detailLedger = null,Object? attendance = null,Object? sellerParty = freezed,Object? buyerParty = freezed,Object? correctionReason = null,Object? vatTotals = null,Object? kind = null,Object? settledByInvoiceId = freezed,Object? settles = null,Object? dueOn = freezed,Object? lineTracks = null,Object? maturityBasis = freezed,Object? legalSnapshot = freezed,Object? documentLanguage = freezed,Object? formatLocale = freezed,Object? paper = freezed,Object? keepsOriginal = null,Object? paymentMethod = null,Object? system = null,}) {
  return _then(_Invoice(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,workspaceId: null == workspaceId ? _self.workspaceId : workspaceId // ignore: cast_nullable_to_non_nullable
as String,memberId: null == memberId ? _self.memberId : memberId // ignore: cast_nullable_to_non_nullable
as String,number: null == number ? _self.number : number // ignore: cast_nullable_to_non_nullable
as String,issuedAt: null == issuedAt ? _self.issuedAt : issuedAt // ignore: cast_nullable_to_non_nullable
as DateTime,period: freezed == period ? _self.period : period // ignore: cast_nullable_to_non_nullable
as String?,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,lines: null == lines ? _self._lines : lines // ignore: cast_nullable_to_non_nullable
as List<InvoiceLine>,totalCents: null == totalCents ? _self.totalCents : totalCents // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,memberName: null == memberName ? _self.memberName : memberName // ignore: cast_nullable_to_non_nullable
as String,memberAddress: null == memberAddress ? _self.memberAddress : memberAddress // ignore: cast_nullable_to_non_nullable
as String,workspaceName: null == workspaceName ? _self.workspaceName : workspaceName // ignore: cast_nullable_to_non_nullable
as String,workspaceAddress: null == workspaceAddress ? _self.workspaceAddress : workspaceAddress // ignore: cast_nullable_to_non_nullable
as String,issuerName: null == issuerName ? _self.issuerName : issuerName // ignore: cast_nullable_to_non_nullable
as String,issuerMemberId: freezed == issuerMemberId ? _self.issuerMemberId : issuerMemberId // ignore: cast_nullable_to_non_nullable
as String?,signature: null == signature ? _self.signature : signature // ignore: cast_nullable_to_non_nullable
as String,voidedAt: freezed == voidedAt ? _self.voidedAt : voidedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,voidedByName: null == voidedByName ? _self.voidedByName : voidedByName // ignore: cast_nullable_to_non_nullable
as String,replacesInvoiceId: freezed == replacesInvoiceId ? _self.replacesInvoiceId : replacesInvoiceId // ignore: cast_nullable_to_non_nullable
as String?,replacesNumber: null == replacesNumber ? _self.replacesNumber : replacesNumber // ignore: cast_nullable_to_non_nullable
as String,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String,creditOfInvoiceId: freezed == creditOfInvoiceId ? _self.creditOfInvoiceId : creditOfInvoiceId // ignore: cast_nullable_to_non_nullable
as String?,detailed: null == detailed ? _self.detailed : detailed // ignore: cast_nullable_to_non_nullable
as bool,detailLedger: null == detailLedger ? _self._detailLedger : detailLedger // ignore: cast_nullable_to_non_nullable
as List<InvoiceDetailEntry>,attendance: null == attendance ? _self._attendance : attendance // ignore: cast_nullable_to_non_nullable
as List<InvoiceAttendance>,sellerParty: freezed == sellerParty ? _self.sellerParty : sellerParty // ignore: cast_nullable_to_non_nullable
as InvoiceParty?,buyerParty: freezed == buyerParty ? _self.buyerParty : buyerParty // ignore: cast_nullable_to_non_nullable
as InvoiceParty?,correctionReason: null == correctionReason ? _self.correctionReason : correctionReason // ignore: cast_nullable_to_non_nullable
as String,vatTotals: null == vatTotals ? _self._vatTotals : vatTotals // ignore: cast_nullable_to_non_nullable
as List<InvoiceVatTotal>,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as InvoiceKind,settledByInvoiceId: freezed == settledByInvoiceId ? _self.settledByInvoiceId : settledByInvoiceId // ignore: cast_nullable_to_non_nullable
as String?,settles: null == settles ? _self._settles : settles // ignore: cast_nullable_to_non_nullable
as List<SettledSource>,dueOn: freezed == dueOn ? _self.dueOn : dueOn // ignore: cast_nullable_to_non_nullable
as DateTime?,lineTracks: null == lineTracks ? _self._lineTracks : lineTracks // ignore: cast_nullable_to_non_nullable
as Map<String, List<LineTrack>>,maturityBasis: freezed == maturityBasis ? _self.maturityBasis : maturityBasis // ignore: cast_nullable_to_non_nullable
as String?,legalSnapshot: freezed == legalSnapshot ? _self._legalSnapshot : legalSnapshot // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>?,documentLanguage: freezed == documentLanguage ? _self.documentLanguage : documentLanguage // ignore: cast_nullable_to_non_nullable
as String?,formatLocale: freezed == formatLocale ? _self.formatLocale : formatLocale // ignore: cast_nullable_to_non_nullable
as String?,paper: freezed == paper ? _self.paper : paper // ignore: cast_nullable_to_non_nullable
as String?,keepsOriginal: null == keepsOriginal ? _self.keepsOriginal : keepsOriginal // ignore: cast_nullable_to_non_nullable
as bool,paymentMethod: null == paymentMethod ? _self.paymentMethod : paymentMethod // ignore: cast_nullable_to_non_nullable
as String,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}

/// Create a copy of Invoice
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$InvoicePartyCopyWith<$Res>? get sellerParty {
    if (_self.sellerParty == null) {
    return null;
  }

  return $InvoicePartyCopyWith<$Res>(_self.sellerParty!, (value) {
    return _then(_self.copyWith(sellerParty: value));
  });
}/// Create a copy of Invoice
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$InvoicePartyCopyWith<$Res>? get buyerParty {
    if (_self.buyerParty == null) {
    return null;
  }

  return $InvoicePartyCopyWith<$Res>(_self.buyerParty!, (value) {
    return _then(_self.copyWith(buyerParty: value));
  });
}
}

// dart format on
