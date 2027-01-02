// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'service_item.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ServiceItem {

 String get id; String get workspaceId; String get name; int get priceCents; bool get active;/// Which VAT rate this service is taxed at (0072); '' = the
/// workspace's default rate. The price stays VAT-INCLUSIVE either way.
 String get vatRateId;/// #731 — units on the shelf; null = not tracked (a service, not a
/// supply).
 int? get stock;/// #2354 — where the service is supplied for VAT: connected with the
/// premises (the default) or a general service.
 SupplyClass get supplyClass;/// #3552 — what a stranger reads about the service; '' = none.
 String get description;/// #3552 — how long it takes, in minutes; null = not time-based.
 int? get durationMinutes;/// #3552 — the group it is listed under; '' = none.
 String get category;/// #4529 — the record of that category; '' = none. [category] is its label now.
 String get categoryId;/// #3552 — shown on the public page only when the business says so.
 bool get isPublic;/// #3552 — the order within its category.
 int get sortOrder;/// #4547 — its stock is managed (`services.stockable`): what makes it a product rather than a service ([kind]).
 bool get stockable;/// #4455 — sold at the till and its boards (`services.sellable`): an item off sale stays in the catalogue.
 bool get sellable;/// A service with a key at the till (`services.at_till`): made on the spot, never counted. Goods have one by being [sellable].
 bool get atTill;/// Whether the business buys it ([ServiceItem.stockable] goods only): what is not bought is not offered on an order to a supplier.
 bool get purchasable;/// #3630 -- how it is offered as a session; [ServiceSessionFacts.none] when it is not.
 ServiceSessionFacts get session;/// #4681 -- its promotional price and dates; [ItemPromotion.none] when it has none.
 ItemPromotion get promotion;/// #2833 -- the terms its public price is compared by; [ServiceOfferTerms.none] when none is stated.
 ServiceOfferTerms get offerTerms;/// #992 — the server's stamp on this row.
 SystemColumns get system;
/// Create a copy of ServiceItem
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ServiceItemCopyWith<ServiceItem> get copyWith => _$ServiceItemCopyWithImpl<ServiceItem>(this as ServiceItem, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ServiceItem;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ServiceItem&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.workspaceId, _this.workspaceId) || other.workspaceId == _this.workspaceId)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.priceCents, _this.priceCents) || other.priceCents == _this.priceCents)&&(identical(other.active, _this.active) || other.active == _this.active)&&(identical(other.vatRateId, _this.vatRateId) || other.vatRateId == _this.vatRateId)&&(identical(other.stock, _this.stock) || other.stock == _this.stock)&&(identical(other.supplyClass, _this.supplyClass) || other.supplyClass == _this.supplyClass)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.durationMinutes, _this.durationMinutes) || other.durationMinutes == _this.durationMinutes)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.categoryId, _this.categoryId) || other.categoryId == _this.categoryId)&&(identical(other.isPublic, _this.isPublic) || other.isPublic == _this.isPublic)&&(identical(other.sortOrder, _this.sortOrder) || other.sortOrder == _this.sortOrder)&&(identical(other.stockable, _this.stockable) || other.stockable == _this.stockable)&&(identical(other.sellable, _this.sellable) || other.sellable == _this.sellable)&&(identical(other.atTill, _this.atTill) || other.atTill == _this.atTill)&&(identical(other.purchasable, _this.purchasable) || other.purchasable == _this.purchasable)&&(identical(other.session, _this.session) || other.session == _this.session)&&(identical(other.promotion, _this.promotion) || other.promotion == _this.promotion)&&(identical(other.offerTerms, _this.offerTerms) || other.offerTerms == _this.offerTerms)&&(identical(other.system, _this.system) || other.system == _this.system));
}


@override
int get hashCode {
  final _this = this as ServiceItem;
  return Object.hashAll([runtimeType,_this.id,_this.workspaceId,_this.name,_this.priceCents,_this.active,_this.vatRateId,_this.stock,_this.supplyClass,_this.description,_this.durationMinutes,_this.category,_this.categoryId,_this.isPublic,_this.sortOrder,_this.stockable,_this.sellable,_this.atTill,_this.purchasable,_this.session,_this.promotion,_this.offerTerms,_this.system]);
}

@override
String toString() {
  final _this = this as ServiceItem;
  return 'ServiceItem(id: ${_this.id}, workspaceId: ${_this.workspaceId}, name: ${_this.name}, priceCents: ${_this.priceCents}, active: ${_this.active}, vatRateId: ${_this.vatRateId}, stock: ${_this.stock}, supplyClass: ${_this.supplyClass}, description: ${_this.description}, durationMinutes: ${_this.durationMinutes}, category: ${_this.category}, categoryId: ${_this.categoryId}, isPublic: ${_this.isPublic}, sortOrder: ${_this.sortOrder}, stockable: ${_this.stockable}, sellable: ${_this.sellable}, atTill: ${_this.atTill}, purchasable: ${_this.purchasable}, session: ${_this.session}, promotion: ${_this.promotion}, offerTerms: ${_this.offerTerms}, system: ${_this.system})';
}


}

/// @nodoc
abstract mixin class $ServiceItemCopyWith<$Res>  {
  factory $ServiceItemCopyWith(ServiceItem value, $Res Function(ServiceItem) _then) = _$ServiceItemCopyWithImpl;
@useResult
$Res call({
 String id, String workspaceId, String name, int priceCents, bool active, String vatRateId, int? stock, SupplyClass supplyClass, String description, int? durationMinutes, String category, String categoryId, bool isPublic, int sortOrder, bool stockable, bool sellable, bool atTill, bool purchasable, ServiceSessionFacts session, ItemPromotion promotion, ServiceOfferTerms offerTerms, SystemColumns system
});




}
/// @nodoc
class _$ServiceItemCopyWithImpl<$Res>
    implements $ServiceItemCopyWith<$Res> {
  _$ServiceItemCopyWithImpl(this._self, this._then);

  final ServiceItem _self;
  final $Res Function(ServiceItem) _then;

/// Create a copy of ServiceItem
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? workspaceId = null,Object? name = null,Object? priceCents = null,Object? active = null,Object? vatRateId = null,Object? stock = freezed,Object? supplyClass = null,Object? description = null,Object? durationMinutes = freezed,Object? category = null,Object? categoryId = null,Object? isPublic = null,Object? sortOrder = null,Object? stockable = null,Object? sellable = null,Object? atTill = null,Object? purchasable = null,Object? session = null,Object? promotion = null,Object? offerTerms = null,Object? system = null,}) {
  return _then(ServiceItem(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,workspaceId: null == workspaceId ? _self.workspaceId : workspaceId // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,priceCents: null == priceCents ? _self.priceCents : priceCents // ignore: cast_nullable_to_non_nullable
as int,active: null == active ? _self.active : active // ignore: cast_nullable_to_non_nullable
as bool,vatRateId: null == vatRateId ? _self.vatRateId : vatRateId // ignore: cast_nullable_to_non_nullable
as String,stock: freezed == stock ? _self.stock : stock // ignore: cast_nullable_to_non_nullable
as int?,supplyClass: null == supplyClass ? _self.supplyClass : supplyClass // ignore: cast_nullable_to_non_nullable
as SupplyClass,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,durationMinutes: freezed == durationMinutes ? _self.durationMinutes : durationMinutes // ignore: cast_nullable_to_non_nullable
as int?,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,categoryId: null == categoryId ? _self.categoryId : categoryId // ignore: cast_nullable_to_non_nullable
as String,isPublic: null == isPublic ? _self.isPublic : isPublic // ignore: cast_nullable_to_non_nullable
as bool,sortOrder: null == sortOrder ? _self.sortOrder : sortOrder // ignore: cast_nullable_to_non_nullable
as int,stockable: null == stockable ? _self.stockable : stockable // ignore: cast_nullable_to_non_nullable
as bool,sellable: null == sellable ? _self.sellable : sellable // ignore: cast_nullable_to_non_nullable
as bool,atTill: null == atTill ? _self.atTill : atTill // ignore: cast_nullable_to_non_nullable
as bool,purchasable: null == purchasable ? _self.purchasable : purchasable // ignore: cast_nullable_to_non_nullable
as bool,session: null == session ? _self.session : session // ignore: cast_nullable_to_non_nullable
as ServiceSessionFacts,promotion: null == promotion ? _self.promotion : promotion // ignore: cast_nullable_to_non_nullable
as ItemPromotion,offerTerms: null == offerTerms ? _self.offerTerms : offerTerms // ignore: cast_nullable_to_non_nullable
as ServiceOfferTerms,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}

}


/// Adds pattern-matching-related methods to [ServiceItem].
extension ServiceItemPatterns on ServiceItem {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ServiceItem value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ServiceItem() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ServiceItem value)  $default,){
final _that = this;
switch (_that) {
case _ServiceItem():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ServiceItem value)?  $default,){
final _that = this;
switch (_that) {
case _ServiceItem() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String workspaceId,  String name,  int priceCents,  bool active,  String vatRateId,  int? stock,  SupplyClass supplyClass,  String description,  int? durationMinutes,  String category,  String categoryId,  bool isPublic,  int sortOrder,  bool stockable,  bool sellable,  bool atTill,  bool purchasable,  ServiceSessionFacts session,  ItemPromotion promotion,  ServiceOfferTerms offerTerms,  SystemColumns system)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ServiceItem() when $default != null:
return $default(_that.id,_that.workspaceId,_that.name,_that.priceCents,_that.active,_that.vatRateId,_that.stock,_that.supplyClass,_that.description,_that.durationMinutes,_that.category,_that.categoryId,_that.isPublic,_that.sortOrder,_that.stockable,_that.sellable,_that.atTill,_that.purchasable,_that.session,_that.promotion,_that.offerTerms,_that.system);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String workspaceId,  String name,  int priceCents,  bool active,  String vatRateId,  int? stock,  SupplyClass supplyClass,  String description,  int? durationMinutes,  String category,  String categoryId,  bool isPublic,  int sortOrder,  bool stockable,  bool sellable,  bool atTill,  bool purchasable,  ServiceSessionFacts session,  ItemPromotion promotion,  ServiceOfferTerms offerTerms,  SystemColumns system)  $default,) {final _that = this;
switch (_that) {
case _ServiceItem():
return $default(_that.id,_that.workspaceId,_that.name,_that.priceCents,_that.active,_that.vatRateId,_that.stock,_that.supplyClass,_that.description,_that.durationMinutes,_that.category,_that.categoryId,_that.isPublic,_that.sortOrder,_that.stockable,_that.sellable,_that.atTill,_that.purchasable,_that.session,_that.promotion,_that.offerTerms,_that.system);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String workspaceId,  String name,  int priceCents,  bool active,  String vatRateId,  int? stock,  SupplyClass supplyClass,  String description,  int? durationMinutes,  String category,  String categoryId,  bool isPublic,  int sortOrder,  bool stockable,  bool sellable,  bool atTill,  bool purchasable,  ServiceSessionFacts session,  ItemPromotion promotion,  ServiceOfferTerms offerTerms,  SystemColumns system)?  $default,) {final _that = this;
switch (_that) {
case _ServiceItem() when $default != null:
return $default(_that.id,_that.workspaceId,_that.name,_that.priceCents,_that.active,_that.vatRateId,_that.stock,_that.supplyClass,_that.description,_that.durationMinutes,_that.category,_that.categoryId,_that.isPublic,_that.sortOrder,_that.stockable,_that.sellable,_that.atTill,_that.purchasable,_that.session,_that.promotion,_that.offerTerms,_that.system);case _:
  return null;

}
}

}

/// @nodoc


class _ServiceItem implements ServiceItem {
  const _ServiceItem({required this.id, required this.workspaceId, required this.name, required this.priceCents, required this.active, this.vatRateId = '', this.stock, this.supplyClass = SupplyClass.property, this.description = '', this.durationMinutes, this.category = '', this.categoryId = '', this.isPublic = false, this.sortOrder = 0, this.stockable = false, this.sellable = true, this.atTill = false, this.purchasable = true, this.session = ServiceSessionFacts.none, this.promotion = ItemPromotion.none, this.offerTerms = ServiceOfferTerms.none, this.system = SystemColumns.none});
  

@override final  String id;
@override final  String workspaceId;
@override final  String name;
@override final  int priceCents;
@override final  bool active;
/// Which VAT rate this service is taxed at (0072); '' = the
/// workspace's default rate. The price stays VAT-INCLUSIVE either way.
@override@JsonKey() final  String vatRateId;
/// #731 — units on the shelf; null = not tracked (a service, not a
/// supply).
@override final  int? stock;
/// #2354 — where the service is supplied for VAT: connected with the
/// premises (the default) or a general service.
@override@JsonKey() final  SupplyClass supplyClass;
/// #3552 — what a stranger reads about the service; '' = none.
@override@JsonKey() final  String description;
/// #3552 — how long it takes, in minutes; null = not time-based.
@override final  int? durationMinutes;
/// #3552 — the group it is listed under; '' = none.
@override@JsonKey() final  String category;
/// #4529 — the record of that category; '' = none. [category] is its label now.
@override@JsonKey() final  String categoryId;
/// #3552 — shown on the public page only when the business says so.
@override@JsonKey() final  bool isPublic;
/// #3552 — the order within its category.
@override@JsonKey() final  int sortOrder;
/// #4547 — its stock is managed (`services.stockable`): what makes it a product rather than a service ([kind]).
@override@JsonKey() final  bool stockable;
/// #4455 — sold at the till and its boards (`services.sellable`): an item off sale stays in the catalogue.
@override@JsonKey() final  bool sellable;
/// A service with a key at the till (`services.at_till`): made on the spot, never counted. Goods have one by being [sellable].
@override@JsonKey() final  bool atTill;
/// Whether the business buys it ([ServiceItem.stockable] goods only): what is not bought is not offered on an order to a supplier.
@override@JsonKey() final  bool purchasable;
/// #3630 -- how it is offered as a session; [ServiceSessionFacts.none] when it is not.
@override@JsonKey() final  ServiceSessionFacts session;
/// #4681 -- its promotional price and dates; [ItemPromotion.none] when it has none.
@override@JsonKey() final  ItemPromotion promotion;
/// #2833 -- the terms its public price is compared by; [ServiceOfferTerms.none] when none is stated.
@override@JsonKey() final  ServiceOfferTerms offerTerms;
/// #992 — the server's stamp on this row.
@override@JsonKey() final  SystemColumns system;

/// Create a copy of ServiceItem
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ServiceItemCopyWith<_ServiceItem> get copyWith => __$ServiceItemCopyWithImpl<_ServiceItem>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ServiceItem&&(identical(other.id, id) || other.id == id)&&(identical(other.workspaceId, workspaceId) || other.workspaceId == workspaceId)&&(identical(other.name, name) || other.name == name)&&(identical(other.priceCents, priceCents) || other.priceCents == priceCents)&&(identical(other.active, active) || other.active == active)&&(identical(other.vatRateId, vatRateId) || other.vatRateId == vatRateId)&&(identical(other.stock, stock) || other.stock == stock)&&(identical(other.supplyClass, supplyClass) || other.supplyClass == supplyClass)&&(identical(other.description, description) || other.description == description)&&(identical(other.durationMinutes, durationMinutes) || other.durationMinutes == durationMinutes)&&(identical(other.category, category) || other.category == category)&&(identical(other.categoryId, categoryId) || other.categoryId == categoryId)&&(identical(other.isPublic, isPublic) || other.isPublic == isPublic)&&(identical(other.sortOrder, sortOrder) || other.sortOrder == sortOrder)&&(identical(other.stockable, stockable) || other.stockable == stockable)&&(identical(other.sellable, sellable) || other.sellable == sellable)&&(identical(other.atTill, atTill) || other.atTill == atTill)&&(identical(other.purchasable, purchasable) || other.purchasable == purchasable)&&(identical(other.session, session) || other.session == session)&&(identical(other.promotion, promotion) || other.promotion == promotion)&&(identical(other.offerTerms, offerTerms) || other.offerTerms == offerTerms)&&(identical(other.system, system) || other.system == system));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,id,workspaceId,name,priceCents,active,vatRateId,stock,supplyClass,description,durationMinutes,category,categoryId,isPublic,sortOrder,stockable,sellable,atTill,purchasable,session,promotion,offerTerms,system]);
}

@override
String toString() {
    return 'ServiceItem(id: $id, workspaceId: $workspaceId, name: $name, priceCents: $priceCents, active: $active, vatRateId: $vatRateId, stock: $stock, supplyClass: $supplyClass, description: $description, durationMinutes: $durationMinutes, category: $category, categoryId: $categoryId, isPublic: $isPublic, sortOrder: $sortOrder, stockable: $stockable, sellable: $sellable, atTill: $atTill, purchasable: $purchasable, session: $session, promotion: $promotion, offerTerms: $offerTerms, system: $system)';
}


}

/// @nodoc
abstract mixin class _$ServiceItemCopyWith<$Res> implements $ServiceItemCopyWith<$Res> {
  factory _$ServiceItemCopyWith(_ServiceItem value, $Res Function(_ServiceItem) _then) = __$ServiceItemCopyWithImpl;
@override @useResult
$Res call({
 String id, String workspaceId, String name, int priceCents, bool active, String vatRateId, int? stock, SupplyClass supplyClass, String description, int? durationMinutes, String category, String categoryId, bool isPublic, int sortOrder, bool stockable, bool sellable, bool atTill, bool purchasable, ServiceSessionFacts session, ItemPromotion promotion, ServiceOfferTerms offerTerms, SystemColumns system
});




}
/// @nodoc
class __$ServiceItemCopyWithImpl<$Res>
    implements _$ServiceItemCopyWith<$Res> {
  __$ServiceItemCopyWithImpl(this._self, this._then);

  final _ServiceItem _self;
  final $Res Function(_ServiceItem) _then;

/// Create a copy of ServiceItem
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? workspaceId = null,Object? name = null,Object? priceCents = null,Object? active = null,Object? vatRateId = null,Object? stock = freezed,Object? supplyClass = null,Object? description = null,Object? durationMinutes = freezed,Object? category = null,Object? categoryId = null,Object? isPublic = null,Object? sortOrder = null,Object? stockable = null,Object? sellable = null,Object? atTill = null,Object? purchasable = null,Object? session = null,Object? promotion = null,Object? offerTerms = null,Object? system = null,}) {
  return _then(_ServiceItem(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,workspaceId: null == workspaceId ? _self.workspaceId : workspaceId // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,priceCents: null == priceCents ? _self.priceCents : priceCents // ignore: cast_nullable_to_non_nullable
as int,active: null == active ? _self.active : active // ignore: cast_nullable_to_non_nullable
as bool,vatRateId: null == vatRateId ? _self.vatRateId : vatRateId // ignore: cast_nullable_to_non_nullable
as String,stock: freezed == stock ? _self.stock : stock // ignore: cast_nullable_to_non_nullable
as int?,supplyClass: null == supplyClass ? _self.supplyClass : supplyClass // ignore: cast_nullable_to_non_nullable
as SupplyClass,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,durationMinutes: freezed == durationMinutes ? _self.durationMinutes : durationMinutes // ignore: cast_nullable_to_non_nullable
as int?,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,categoryId: null == categoryId ? _self.categoryId : categoryId // ignore: cast_nullable_to_non_nullable
as String,isPublic: null == isPublic ? _self.isPublic : isPublic // ignore: cast_nullable_to_non_nullable
as bool,sortOrder: null == sortOrder ? _self.sortOrder : sortOrder // ignore: cast_nullable_to_non_nullable
as int,stockable: null == stockable ? _self.stockable : stockable // ignore: cast_nullable_to_non_nullable
as bool,sellable: null == sellable ? _self.sellable : sellable // ignore: cast_nullable_to_non_nullable
as bool,atTill: null == atTill ? _self.atTill : atTill // ignore: cast_nullable_to_non_nullable
as bool,purchasable: null == purchasable ? _self.purchasable : purchasable // ignore: cast_nullable_to_non_nullable
as bool,session: null == session ? _self.session : session // ignore: cast_nullable_to_non_nullable
as ServiceSessionFacts,promotion: null == promotion ? _self.promotion : promotion // ignore: cast_nullable_to_non_nullable
as ItemPromotion,offerTerms: null == offerTerms ? _self.offerTerms : offerTerms // ignore: cast_nullable_to_non_nullable
as ServiceOfferTerms,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}


}

// dart format on
