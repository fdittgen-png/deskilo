// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'member.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$Member {

 String get id; String get workspaceId; String get userId;/// Stable person; userId remains the optional local login link.
 String? get personId;/// Null inherits the profile document language; empty follows workspace.
 String? get preferredLocaleOverride; bool get isAdmin; bool get isOwner; MemberStatus get status;/// Subscription percentage 1–100 (ADR 0008): the membership level the
/// fee band and the half-day entitlement derive from.
 int get subscriptionPct;/// What happens once the member has used their whole monthly
/// entitlement (migration 0041): blocked (default), pay-as-you-go, or
/// buy-a-package.
 OveragePolicy get overagePolicy;/// Wall-mounted tablet account (migration 0043): the app locks to the
/// plan view; real members act through it by presenting a badge.
 bool get isKiosk;/// Cap on simultaneous open reservations (migration 0044): at most
/// this many bookings with status reserved/checked-in that have not
/// ended yet. Null = unlimited. Set by owner/admins for OTHERS only —
/// never self-service.
 int? get maxActiveReservations;/// Explicit permission to hold OVERLAPPING bookings (#628, migration
/// 0119): how many active reservations may cover the same moment.
/// Null = follow `booking_rules.simultaneous_reservations`, itself
/// defaulting to 1 — the historical one place at a time. Set by
/// owner/admins for OTHERS only, never self-service.
 int? get maxSimultaneousReservations;/// #985 — who this member is for VAT (`members.vat_treatment`,
/// 0182): the wire of `VatTreatment`. 'auto' is today's rule.
 String get vatTreatment;/// #985 — the reason printed when the buyer is exempt.
 String get vatExemptionReason;/// #1916 (0349) — whether this customer acts as a `business` or a
/// `consumer`; null = not stated (the workspace default applies).
 String? get customerCapacity;/// #2358 (0414) — where this customer receives e-invoices (BT-49),
/// its EAS scheme, and the county or province of its address
/// (BT-54). Frozen into each invoice's buyer snapshot.
 String get einvoiceEndpointId; String get einvoiceEndpointScheme; String get billingSubdivision;/// How this customer usually pays: the stored word of the list of payment
/// methods; null = not stated.
 String? get defaultPaymentMethod;/// Whether an order made this customer for one sale.
 bool get oneTime;/// The last check of this customer's VAT number; null = never checked.
/// Written by the server's check only: no save of a member sends it.
 MemberVatCheck? get vatCheck;/// Whether this member may reserve/check into a WHOLE level (0050);
/// granted by the owner or an admin, never self-set.
 bool get canReserveLevel;/// Co-ownership (0058): active = owner permissions now + automatic
/// succession; passive = successor-in-waiting.
 CoOwnerStatus get coOwner;/// When this member joined the workspace (`members.joined_at`).
///
/// #793 — it is what lets the avatar monograms be first-come,
/// first-served: the letters a member is given never move again
/// because someone with an earlier name joined later.
 DateTime? get joinedAt;/// #887 — the identity of a MANAGED member (no account yet): what
/// the admin typed, carried until the person claims the profile.
/// Empty once claimed — the data then lives on their profile.
/// The PUBLIC half of a managed identity (0161): name, company and
/// country — what a co-member legitimately sees. The contact and tax
/// fields live behind [ManagedProfileAccess] and arrive only through
/// `managed_identity_of`, which logs the read.
 PersonalInfo get managedIdentity;/// #914 — the addressee line, derived server-side, readable by every
/// member because the directory needs a name.
 String get managedName;/// #928 — "N° adhérent": drawn from the workspace's `member` series
/// when the membership is created, never changed, frozen into every
/// invoice's buyer party. '' only for rows older than 0165's backfill.
 String get memberNumber;/// #945 — the site whose address this member's documents carry; null
/// is the workspace's default site.
 String? get homeSiteId;/// #914 — who may administer this profile: roles, named members, or
/// both. Empty = the rule nobody narrowed (owner and admin).
 Map<String, dynamic> get managedAccess;/// #887 — when the person took the profile over; null while managed
/// and for members who joined by themselves.
 DateTime? get claimedAt;/// The record this one was joined into; null for a record of its own. A joined record keeps its number and its
/// documents and is offered nowhere.
 String? get joinedInto;/// #1110 — how this membership began. Defaults to [MemberOrigin.unknown]
/// rather than a guess: a row from a server that predates 0200 has
/// no answer, and inventing one would put a wrong chip on a real
/// person's profile.
 MemberOrigin get origin;/// #881 — the member's own payment conditions (keys on top of the
/// workspace's); null = inherit everything. Changed only through a
/// validated payment_terms_change request.
 PaymentTerms? get paymentTerms;/// #4522 -- the member's own payment-term profile; null = the business's default. Changed only through a validated
/// payment_terms_change request.
 String? get paymentTermProfileId;/// #992 — the server's stamp on this row.
 SystemColumns get system;
/// Create a copy of Member
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MemberCopyWith<Member> get copyWith => _$MemberCopyWithImpl<Member>(this as Member, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as Member;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Member&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.workspaceId, _this.workspaceId) || other.workspaceId == _this.workspaceId)&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.personId, _this.personId) || other.personId == _this.personId)&&(identical(other.preferredLocaleOverride, _this.preferredLocaleOverride) || other.preferredLocaleOverride == _this.preferredLocaleOverride)&&(identical(other.isAdmin, _this.isAdmin) || other.isAdmin == _this.isAdmin)&&(identical(other.isOwner, _this.isOwner) || other.isOwner == _this.isOwner)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.subscriptionPct, _this.subscriptionPct) || other.subscriptionPct == _this.subscriptionPct)&&(identical(other.overagePolicy, _this.overagePolicy) || other.overagePolicy == _this.overagePolicy)&&(identical(other.isKiosk, _this.isKiosk) || other.isKiosk == _this.isKiosk)&&(identical(other.maxActiveReservations, _this.maxActiveReservations) || other.maxActiveReservations == _this.maxActiveReservations)&&(identical(other.maxSimultaneousReservations, _this.maxSimultaneousReservations) || other.maxSimultaneousReservations == _this.maxSimultaneousReservations)&&(identical(other.vatTreatment, _this.vatTreatment) || other.vatTreatment == _this.vatTreatment)&&(identical(other.vatExemptionReason, _this.vatExemptionReason) || other.vatExemptionReason == _this.vatExemptionReason)&&(identical(other.customerCapacity, _this.customerCapacity) || other.customerCapacity == _this.customerCapacity)&&(identical(other.einvoiceEndpointId, _this.einvoiceEndpointId) || other.einvoiceEndpointId == _this.einvoiceEndpointId)&&(identical(other.einvoiceEndpointScheme, _this.einvoiceEndpointScheme) || other.einvoiceEndpointScheme == _this.einvoiceEndpointScheme)&&(identical(other.billingSubdivision, _this.billingSubdivision) || other.billingSubdivision == _this.billingSubdivision)&&(identical(other.defaultPaymentMethod, _this.defaultPaymentMethod) || other.defaultPaymentMethod == _this.defaultPaymentMethod)&&(identical(other.oneTime, _this.oneTime) || other.oneTime == _this.oneTime)&&(identical(other.vatCheck, _this.vatCheck) || other.vatCheck == _this.vatCheck)&&(identical(other.canReserveLevel, _this.canReserveLevel) || other.canReserveLevel == _this.canReserveLevel)&&(identical(other.coOwner, _this.coOwner) || other.coOwner == _this.coOwner)&&(identical(other.joinedAt, _this.joinedAt) || other.joinedAt == _this.joinedAt)&&(identical(other.managedIdentity, _this.managedIdentity) || other.managedIdentity == _this.managedIdentity)&&(identical(other.managedName, _this.managedName) || other.managedName == _this.managedName)&&(identical(other.memberNumber, _this.memberNumber) || other.memberNumber == _this.memberNumber)&&(identical(other.homeSiteId, _this.homeSiteId) || other.homeSiteId == _this.homeSiteId)&&const DeepCollectionEquality().equals(other.managedAccess, _this.managedAccess)&&(identical(other.claimedAt, _this.claimedAt) || other.claimedAt == _this.claimedAt)&&(identical(other.joinedInto, _this.joinedInto) || other.joinedInto == _this.joinedInto)&&(identical(other.origin, _this.origin) || other.origin == _this.origin)&&(identical(other.paymentTerms, _this.paymentTerms) || other.paymentTerms == _this.paymentTerms)&&(identical(other.paymentTermProfileId, _this.paymentTermProfileId) || other.paymentTermProfileId == _this.paymentTermProfileId)&&(identical(other.system, _this.system) || other.system == _this.system));
}


@override
int get hashCode {
  final _this = this as Member;
  return Object.hashAll([runtimeType,_this.id,_this.workspaceId,_this.userId,_this.personId,_this.preferredLocaleOverride,_this.isAdmin,_this.isOwner,_this.status,_this.subscriptionPct,_this.overagePolicy,_this.isKiosk,_this.maxActiveReservations,_this.maxSimultaneousReservations,_this.vatTreatment,_this.vatExemptionReason,_this.customerCapacity,_this.einvoiceEndpointId,_this.einvoiceEndpointScheme,_this.billingSubdivision,_this.defaultPaymentMethod,_this.oneTime,_this.vatCheck,_this.canReserveLevel,_this.coOwner,_this.joinedAt,_this.managedIdentity,_this.managedName,_this.memberNumber,_this.homeSiteId,const DeepCollectionEquality().hash(_this.managedAccess),_this.claimedAt,_this.joinedInto,_this.origin,_this.paymentTerms,_this.paymentTermProfileId,_this.system]);
}

@override
String toString() {
  final _this = this as Member;
  return 'Member(id: ${_this.id}, workspaceId: ${_this.workspaceId}, userId: ${_this.userId}, personId: ${_this.personId}, preferredLocaleOverride: ${_this.preferredLocaleOverride}, isAdmin: ${_this.isAdmin}, isOwner: ${_this.isOwner}, status: ${_this.status}, subscriptionPct: ${_this.subscriptionPct}, overagePolicy: ${_this.overagePolicy}, isKiosk: ${_this.isKiosk}, maxActiveReservations: ${_this.maxActiveReservations}, maxSimultaneousReservations: ${_this.maxSimultaneousReservations}, vatTreatment: ${_this.vatTreatment}, vatExemptionReason: ${_this.vatExemptionReason}, customerCapacity: ${_this.customerCapacity}, einvoiceEndpointId: ${_this.einvoiceEndpointId}, einvoiceEndpointScheme: ${_this.einvoiceEndpointScheme}, billingSubdivision: ${_this.billingSubdivision}, defaultPaymentMethod: ${_this.defaultPaymentMethod}, oneTime: ${_this.oneTime}, vatCheck: ${_this.vatCheck}, canReserveLevel: ${_this.canReserveLevel}, coOwner: ${_this.coOwner}, joinedAt: ${_this.joinedAt}, managedIdentity: ${_this.managedIdentity}, managedName: ${_this.managedName}, memberNumber: ${_this.memberNumber}, homeSiteId: ${_this.homeSiteId}, managedAccess: ${_this.managedAccess}, claimedAt: ${_this.claimedAt}, joinedInto: ${_this.joinedInto}, origin: ${_this.origin}, paymentTerms: ${_this.paymentTerms}, paymentTermProfileId: ${_this.paymentTermProfileId}, system: ${_this.system})';
}


}

/// @nodoc
abstract mixin class $MemberCopyWith<$Res>  {
  factory $MemberCopyWith(Member value, $Res Function(Member) _then) = _$MemberCopyWithImpl;
@useResult
$Res call({
 String id, String workspaceId, String userId, String? personId, String? preferredLocaleOverride, bool isAdmin, bool isOwner, MemberStatus status, int subscriptionPct, OveragePolicy overagePolicy, bool isKiosk, int? maxActiveReservations, int? maxSimultaneousReservations, String vatTreatment, String vatExemptionReason, String? customerCapacity, String einvoiceEndpointId, String einvoiceEndpointScheme, String billingSubdivision, String? defaultPaymentMethod, bool oneTime, MemberVatCheck? vatCheck, bool canReserveLevel, CoOwnerStatus coOwner, DateTime? joinedAt, PersonalInfo managedIdentity, String managedName, String memberNumber, String? homeSiteId, Map<String, dynamic> managedAccess, DateTime? claimedAt, String? joinedInto, MemberOrigin origin, PaymentTerms? paymentTerms, String? paymentTermProfileId, SystemColumns system
});




}
/// @nodoc
class _$MemberCopyWithImpl<$Res>
    implements $MemberCopyWith<$Res> {
  _$MemberCopyWithImpl(this._self, this._then);

  final Member _self;
  final $Res Function(Member) _then;

/// Create a copy of Member
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? workspaceId = null,Object? userId = null,Object? personId = freezed,Object? preferredLocaleOverride = freezed,Object? isAdmin = null,Object? isOwner = null,Object? status = null,Object? subscriptionPct = null,Object? overagePolicy = null,Object? isKiosk = null,Object? maxActiveReservations = freezed,Object? maxSimultaneousReservations = freezed,Object? vatTreatment = null,Object? vatExemptionReason = null,Object? customerCapacity = freezed,Object? einvoiceEndpointId = null,Object? einvoiceEndpointScheme = null,Object? billingSubdivision = null,Object? defaultPaymentMethod = freezed,Object? oneTime = null,Object? vatCheck = freezed,Object? canReserveLevel = null,Object? coOwner = null,Object? joinedAt = freezed,Object? managedIdentity = null,Object? managedName = null,Object? memberNumber = null,Object? homeSiteId = freezed,Object? managedAccess = null,Object? claimedAt = freezed,Object? joinedInto = freezed,Object? origin = null,Object? paymentTerms = freezed,Object? paymentTermProfileId = freezed,Object? system = null,}) {
  return _then(Member(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,workspaceId: null == workspaceId ? _self.workspaceId : workspaceId // ignore: cast_nullable_to_non_nullable
as String,userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,personId: freezed == personId ? _self.personId : personId // ignore: cast_nullable_to_non_nullable
as String?,preferredLocaleOverride: freezed == preferredLocaleOverride ? _self.preferredLocaleOverride : preferredLocaleOverride // ignore: cast_nullable_to_non_nullable
as String?,isAdmin: null == isAdmin ? _self.isAdmin : isAdmin // ignore: cast_nullable_to_non_nullable
as bool,isOwner: null == isOwner ? _self.isOwner : isOwner // ignore: cast_nullable_to_non_nullable
as bool,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as MemberStatus,subscriptionPct: null == subscriptionPct ? _self.subscriptionPct : subscriptionPct // ignore: cast_nullable_to_non_nullable
as int,overagePolicy: null == overagePolicy ? _self.overagePolicy : overagePolicy // ignore: cast_nullable_to_non_nullable
as OveragePolicy,isKiosk: null == isKiosk ? _self.isKiosk : isKiosk // ignore: cast_nullable_to_non_nullable
as bool,maxActiveReservations: freezed == maxActiveReservations ? _self.maxActiveReservations : maxActiveReservations // ignore: cast_nullable_to_non_nullable
as int?,maxSimultaneousReservations: freezed == maxSimultaneousReservations ? _self.maxSimultaneousReservations : maxSimultaneousReservations // ignore: cast_nullable_to_non_nullable
as int?,vatTreatment: null == vatTreatment ? _self.vatTreatment : vatTreatment // ignore: cast_nullable_to_non_nullable
as String,vatExemptionReason: null == vatExemptionReason ? _self.vatExemptionReason : vatExemptionReason // ignore: cast_nullable_to_non_nullable
as String,customerCapacity: freezed == customerCapacity ? _self.customerCapacity : customerCapacity // ignore: cast_nullable_to_non_nullable
as String?,einvoiceEndpointId: null == einvoiceEndpointId ? _self.einvoiceEndpointId : einvoiceEndpointId // ignore: cast_nullable_to_non_nullable
as String,einvoiceEndpointScheme: null == einvoiceEndpointScheme ? _self.einvoiceEndpointScheme : einvoiceEndpointScheme // ignore: cast_nullable_to_non_nullable
as String,billingSubdivision: null == billingSubdivision ? _self.billingSubdivision : billingSubdivision // ignore: cast_nullable_to_non_nullable
as String,defaultPaymentMethod: freezed == defaultPaymentMethod ? _self.defaultPaymentMethod : defaultPaymentMethod // ignore: cast_nullable_to_non_nullable
as String?,oneTime: null == oneTime ? _self.oneTime : oneTime // ignore: cast_nullable_to_non_nullable
as bool,vatCheck: freezed == vatCheck ? _self.vatCheck : vatCheck // ignore: cast_nullable_to_non_nullable
as MemberVatCheck?,canReserveLevel: null == canReserveLevel ? _self.canReserveLevel : canReserveLevel // ignore: cast_nullable_to_non_nullable
as bool,coOwner: null == coOwner ? _self.coOwner : coOwner // ignore: cast_nullable_to_non_nullable
as CoOwnerStatus,joinedAt: freezed == joinedAt ? _self.joinedAt : joinedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,managedIdentity: null == managedIdentity ? _self.managedIdentity : managedIdentity // ignore: cast_nullable_to_non_nullable
as PersonalInfo,managedName: null == managedName ? _self.managedName : managedName // ignore: cast_nullable_to_non_nullable
as String,memberNumber: null == memberNumber ? _self.memberNumber : memberNumber // ignore: cast_nullable_to_non_nullable
as String,homeSiteId: freezed == homeSiteId ? _self.homeSiteId : homeSiteId // ignore: cast_nullable_to_non_nullable
as String?,managedAccess: null == managedAccess ? _self.managedAccess : managedAccess // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,claimedAt: freezed == claimedAt ? _self.claimedAt : claimedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,joinedInto: freezed == joinedInto ? _self.joinedInto : joinedInto // ignore: cast_nullable_to_non_nullable
as String?,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as MemberOrigin,paymentTerms: freezed == paymentTerms ? _self.paymentTerms : paymentTerms // ignore: cast_nullable_to_non_nullable
as PaymentTerms?,paymentTermProfileId: freezed == paymentTermProfileId ? _self.paymentTermProfileId : paymentTermProfileId // ignore: cast_nullable_to_non_nullable
as String?,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}

}


/// Adds pattern-matching-related methods to [Member].
extension MemberPatterns on Member {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Member value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Member() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Member value)  $default,){
final _that = this;
switch (_that) {
case _Member():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Member value)?  $default,){
final _that = this;
switch (_that) {
case _Member() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String workspaceId,  String userId,  String? personId,  String? preferredLocaleOverride,  bool isAdmin,  bool isOwner,  MemberStatus status,  int subscriptionPct,  OveragePolicy overagePolicy,  bool isKiosk,  int? maxActiveReservations,  int? maxSimultaneousReservations,  String vatTreatment,  String vatExemptionReason,  String? customerCapacity,  String einvoiceEndpointId,  String einvoiceEndpointScheme,  String billingSubdivision,  String? defaultPaymentMethod,  bool oneTime,  MemberVatCheck? vatCheck,  bool canReserveLevel,  CoOwnerStatus coOwner,  DateTime? joinedAt,  PersonalInfo managedIdentity,  String managedName,  String memberNumber,  String? homeSiteId,  Map<String, dynamic> managedAccess,  DateTime? claimedAt,  String? joinedInto,  MemberOrigin origin,  PaymentTerms? paymentTerms,  String? paymentTermProfileId,  SystemColumns system)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Member() when $default != null:
return $default(_that.id,_that.workspaceId,_that.userId,_that.personId,_that.preferredLocaleOverride,_that.isAdmin,_that.isOwner,_that.status,_that.subscriptionPct,_that.overagePolicy,_that.isKiosk,_that.maxActiveReservations,_that.maxSimultaneousReservations,_that.vatTreatment,_that.vatExemptionReason,_that.customerCapacity,_that.einvoiceEndpointId,_that.einvoiceEndpointScheme,_that.billingSubdivision,_that.defaultPaymentMethod,_that.oneTime,_that.vatCheck,_that.canReserveLevel,_that.coOwner,_that.joinedAt,_that.managedIdentity,_that.managedName,_that.memberNumber,_that.homeSiteId,_that.managedAccess,_that.claimedAt,_that.joinedInto,_that.origin,_that.paymentTerms,_that.paymentTermProfileId,_that.system);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String workspaceId,  String userId,  String? personId,  String? preferredLocaleOverride,  bool isAdmin,  bool isOwner,  MemberStatus status,  int subscriptionPct,  OveragePolicy overagePolicy,  bool isKiosk,  int? maxActiveReservations,  int? maxSimultaneousReservations,  String vatTreatment,  String vatExemptionReason,  String? customerCapacity,  String einvoiceEndpointId,  String einvoiceEndpointScheme,  String billingSubdivision,  String? defaultPaymentMethod,  bool oneTime,  MemberVatCheck? vatCheck,  bool canReserveLevel,  CoOwnerStatus coOwner,  DateTime? joinedAt,  PersonalInfo managedIdentity,  String managedName,  String memberNumber,  String? homeSiteId,  Map<String, dynamic> managedAccess,  DateTime? claimedAt,  String? joinedInto,  MemberOrigin origin,  PaymentTerms? paymentTerms,  String? paymentTermProfileId,  SystemColumns system)  $default,) {final _that = this;
switch (_that) {
case _Member():
return $default(_that.id,_that.workspaceId,_that.userId,_that.personId,_that.preferredLocaleOverride,_that.isAdmin,_that.isOwner,_that.status,_that.subscriptionPct,_that.overagePolicy,_that.isKiosk,_that.maxActiveReservations,_that.maxSimultaneousReservations,_that.vatTreatment,_that.vatExemptionReason,_that.customerCapacity,_that.einvoiceEndpointId,_that.einvoiceEndpointScheme,_that.billingSubdivision,_that.defaultPaymentMethod,_that.oneTime,_that.vatCheck,_that.canReserveLevel,_that.coOwner,_that.joinedAt,_that.managedIdentity,_that.managedName,_that.memberNumber,_that.homeSiteId,_that.managedAccess,_that.claimedAt,_that.joinedInto,_that.origin,_that.paymentTerms,_that.paymentTermProfileId,_that.system);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String workspaceId,  String userId,  String? personId,  String? preferredLocaleOverride,  bool isAdmin,  bool isOwner,  MemberStatus status,  int subscriptionPct,  OveragePolicy overagePolicy,  bool isKiosk,  int? maxActiveReservations,  int? maxSimultaneousReservations,  String vatTreatment,  String vatExemptionReason,  String? customerCapacity,  String einvoiceEndpointId,  String einvoiceEndpointScheme,  String billingSubdivision,  String? defaultPaymentMethod,  bool oneTime,  MemberVatCheck? vatCheck,  bool canReserveLevel,  CoOwnerStatus coOwner,  DateTime? joinedAt,  PersonalInfo managedIdentity,  String managedName,  String memberNumber,  String? homeSiteId,  Map<String, dynamic> managedAccess,  DateTime? claimedAt,  String? joinedInto,  MemberOrigin origin,  PaymentTerms? paymentTerms,  String? paymentTermProfileId,  SystemColumns system)?  $default,) {final _that = this;
switch (_that) {
case _Member() when $default != null:
return $default(_that.id,_that.workspaceId,_that.userId,_that.personId,_that.preferredLocaleOverride,_that.isAdmin,_that.isOwner,_that.status,_that.subscriptionPct,_that.overagePolicy,_that.isKiosk,_that.maxActiveReservations,_that.maxSimultaneousReservations,_that.vatTreatment,_that.vatExemptionReason,_that.customerCapacity,_that.einvoiceEndpointId,_that.einvoiceEndpointScheme,_that.billingSubdivision,_that.defaultPaymentMethod,_that.oneTime,_that.vatCheck,_that.canReserveLevel,_that.coOwner,_that.joinedAt,_that.managedIdentity,_that.managedName,_that.memberNumber,_that.homeSiteId,_that.managedAccess,_that.claimedAt,_that.joinedInto,_that.origin,_that.paymentTerms,_that.paymentTermProfileId,_that.system);case _:
  return null;

}
}

}

/// @nodoc


class _Member extends Member {
  const _Member({required this.id, required this.workspaceId, required this.userId, this.personId, this.preferredLocaleOverride, required this.isAdmin, required this.isOwner, required this.status, this.subscriptionPct = 100, this.overagePolicy = OveragePolicy.blocked, this.isKiosk = false, this.maxActiveReservations, this.maxSimultaneousReservations, this.vatTreatment = 'auto', this.vatExemptionReason = '', this.customerCapacity, this.einvoiceEndpointId = '', this.einvoiceEndpointScheme = '', this.billingSubdivision = '', this.defaultPaymentMethod, this.oneTime = false, this.vatCheck, this.canReserveLevel = false, this.coOwner = CoOwnerStatus.none, this.joinedAt, this.managedIdentity = PersonalInfo.empty, this.managedName = '', this.memberNumber = '', this.homeSiteId,  Map<String, dynamic> managedAccess = const <String, dynamic>{}, this.claimedAt, this.joinedInto, this.origin = MemberOrigin.unknown, this.paymentTerms, this.paymentTermProfileId, this.system = SystemColumns.none}): _managedAccess = managedAccess,super._();
  

@override final  String id;
@override final  String workspaceId;
@override final  String userId;
/// Stable person; userId remains the optional local login link.
@override final  String? personId;
/// Null inherits the profile document language; empty follows workspace.
@override final  String? preferredLocaleOverride;
@override final  bool isAdmin;
@override final  bool isOwner;
@override final  MemberStatus status;
/// Subscription percentage 1–100 (ADR 0008): the membership level the
/// fee band and the half-day entitlement derive from.
@override@JsonKey() final  int subscriptionPct;
/// What happens once the member has used their whole monthly
/// entitlement (migration 0041): blocked (default), pay-as-you-go, or
/// buy-a-package.
@override@JsonKey() final  OveragePolicy overagePolicy;
/// Wall-mounted tablet account (migration 0043): the app locks to the
/// plan view; real members act through it by presenting a badge.
@override@JsonKey() final  bool isKiosk;
/// Cap on simultaneous open reservations (migration 0044): at most
/// this many bookings with status reserved/checked-in that have not
/// ended yet. Null = unlimited. Set by owner/admins for OTHERS only —
/// never self-service.
@override final  int? maxActiveReservations;
/// Explicit permission to hold OVERLAPPING bookings (#628, migration
/// 0119): how many active reservations may cover the same moment.
/// Null = follow `booking_rules.simultaneous_reservations`, itself
/// defaulting to 1 — the historical one place at a time. Set by
/// owner/admins for OTHERS only, never self-service.
@override final  int? maxSimultaneousReservations;
/// #985 — who this member is for VAT (`members.vat_treatment`,
/// 0182): the wire of `VatTreatment`. 'auto' is today's rule.
@override@JsonKey() final  String vatTreatment;
/// #985 — the reason printed when the buyer is exempt.
@override@JsonKey() final  String vatExemptionReason;
/// #1916 (0349) — whether this customer acts as a `business` or a
/// `consumer`; null = not stated (the workspace default applies).
@override final  String? customerCapacity;
/// #2358 (0414) — where this customer receives e-invoices (BT-49),
/// its EAS scheme, and the county or province of its address
/// (BT-54). Frozen into each invoice's buyer snapshot.
@override@JsonKey() final  String einvoiceEndpointId;
@override@JsonKey() final  String einvoiceEndpointScheme;
@override@JsonKey() final  String billingSubdivision;
/// How this customer usually pays: the stored word of the list of payment
/// methods; null = not stated.
@override final  String? defaultPaymentMethod;
/// Whether an order made this customer for one sale.
@override@JsonKey() final  bool oneTime;
/// The last check of this customer's VAT number; null = never checked.
/// Written by the server's check only: no save of a member sends it.
@override final  MemberVatCheck? vatCheck;
/// Whether this member may reserve/check into a WHOLE level (0050);
/// granted by the owner or an admin, never self-set.
@override@JsonKey() final  bool canReserveLevel;
/// Co-ownership (0058): active = owner permissions now + automatic
/// succession; passive = successor-in-waiting.
@override@JsonKey() final  CoOwnerStatus coOwner;
/// When this member joined the workspace (`members.joined_at`).
///
/// #793 — it is what lets the avatar monograms be first-come,
/// first-served: the letters a member is given never move again
/// because someone with an earlier name joined later.
@override final  DateTime? joinedAt;
/// #887 — the identity of a MANAGED member (no account yet): what
/// the admin typed, carried until the person claims the profile.
/// Empty once claimed — the data then lives on their profile.
/// The PUBLIC half of a managed identity (0161): name, company and
/// country — what a co-member legitimately sees. The contact and tax
/// fields live behind [ManagedProfileAccess] and arrive only through
/// `managed_identity_of`, which logs the read.
@override@JsonKey() final  PersonalInfo managedIdentity;
/// #914 — the addressee line, derived server-side, readable by every
/// member because the directory needs a name.
@override@JsonKey() final  String managedName;
/// #928 — "N° adhérent": drawn from the workspace's `member` series
/// when the membership is created, never changed, frozen into every
/// invoice's buyer party. '' only for rows older than 0165's backfill.
@override@JsonKey() final  String memberNumber;
/// #945 — the site whose address this member's documents carry; null
/// is the workspace's default site.
@override final  String? homeSiteId;
/// #914 — who may administer this profile: roles, named members, or
/// both. Empty = the rule nobody narrowed (owner and admin).
 final  Map<String, dynamic> _managedAccess;
/// #914 — who may administer this profile: roles, named members, or
/// both. Empty = the rule nobody narrowed (owner and admin).
@override@JsonKey() Map<String, dynamic> get managedAccess {
  if (_managedAccess is EqualUnmodifiableMapView) return _managedAccess;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_managedAccess);
}

/// #887 — when the person took the profile over; null while managed
/// and for members who joined by themselves.
@override final  DateTime? claimedAt;
/// The record this one was joined into; null for a record of its own. A joined record keeps its number and its
/// documents and is offered nowhere.
@override final  String? joinedInto;
/// #1110 — how this membership began. Defaults to [MemberOrigin.unknown]
/// rather than a guess: a row from a server that predates 0200 has
/// no answer, and inventing one would put a wrong chip on a real
/// person's profile.
@override@JsonKey() final  MemberOrigin origin;
/// #881 — the member's own payment conditions (keys on top of the
/// workspace's); null = inherit everything. Changed only through a
/// validated payment_terms_change request.
@override final  PaymentTerms? paymentTerms;
/// #4522 -- the member's own payment-term profile; null = the business's default. Changed only through a validated
/// payment_terms_change request.
@override final  String? paymentTermProfileId;
/// #992 — the server's stamp on this row.
@override@JsonKey() final  SystemColumns system;

/// Create a copy of Member
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MemberCopyWith<_Member> get copyWith => __$MemberCopyWithImpl<_Member>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Member&&(identical(other.id, id) || other.id == id)&&(identical(other.workspaceId, workspaceId) || other.workspaceId == workspaceId)&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.personId, personId) || other.personId == personId)&&(identical(other.preferredLocaleOverride, preferredLocaleOverride) || other.preferredLocaleOverride == preferredLocaleOverride)&&(identical(other.isAdmin, isAdmin) || other.isAdmin == isAdmin)&&(identical(other.isOwner, isOwner) || other.isOwner == isOwner)&&(identical(other.status, status) || other.status == status)&&(identical(other.subscriptionPct, subscriptionPct) || other.subscriptionPct == subscriptionPct)&&(identical(other.overagePolicy, overagePolicy) || other.overagePolicy == overagePolicy)&&(identical(other.isKiosk, isKiosk) || other.isKiosk == isKiosk)&&(identical(other.maxActiveReservations, maxActiveReservations) || other.maxActiveReservations == maxActiveReservations)&&(identical(other.maxSimultaneousReservations, maxSimultaneousReservations) || other.maxSimultaneousReservations == maxSimultaneousReservations)&&(identical(other.vatTreatment, vatTreatment) || other.vatTreatment == vatTreatment)&&(identical(other.vatExemptionReason, vatExemptionReason) || other.vatExemptionReason == vatExemptionReason)&&(identical(other.customerCapacity, customerCapacity) || other.customerCapacity == customerCapacity)&&(identical(other.einvoiceEndpointId, einvoiceEndpointId) || other.einvoiceEndpointId == einvoiceEndpointId)&&(identical(other.einvoiceEndpointScheme, einvoiceEndpointScheme) || other.einvoiceEndpointScheme == einvoiceEndpointScheme)&&(identical(other.billingSubdivision, billingSubdivision) || other.billingSubdivision == billingSubdivision)&&(identical(other.defaultPaymentMethod, defaultPaymentMethod) || other.defaultPaymentMethod == defaultPaymentMethod)&&(identical(other.oneTime, oneTime) || other.oneTime == oneTime)&&(identical(other.vatCheck, vatCheck) || other.vatCheck == vatCheck)&&(identical(other.canReserveLevel, canReserveLevel) || other.canReserveLevel == canReserveLevel)&&(identical(other.coOwner, coOwner) || other.coOwner == coOwner)&&(identical(other.joinedAt, joinedAt) || other.joinedAt == joinedAt)&&(identical(other.managedIdentity, managedIdentity) || other.managedIdentity == managedIdentity)&&(identical(other.managedName, managedName) || other.managedName == managedName)&&(identical(other.memberNumber, memberNumber) || other.memberNumber == memberNumber)&&(identical(other.homeSiteId, homeSiteId) || other.homeSiteId == homeSiteId)&&const DeepCollectionEquality().equals(other.managedAccess, _managedAccess)&&(identical(other.claimedAt, claimedAt) || other.claimedAt == claimedAt)&&(identical(other.joinedInto, joinedInto) || other.joinedInto == joinedInto)&&(identical(other.origin, origin) || other.origin == origin)&&(identical(other.paymentTerms, paymentTerms) || other.paymentTerms == paymentTerms)&&(identical(other.paymentTermProfileId, paymentTermProfileId) || other.paymentTermProfileId == paymentTermProfileId)&&(identical(other.system, system) || other.system == system));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,id,workspaceId,userId,personId,preferredLocaleOverride,isAdmin,isOwner,status,subscriptionPct,overagePolicy,isKiosk,maxActiveReservations,maxSimultaneousReservations,vatTreatment,vatExemptionReason,customerCapacity,einvoiceEndpointId,einvoiceEndpointScheme,billingSubdivision,defaultPaymentMethod,oneTime,vatCheck,canReserveLevel,coOwner,joinedAt,managedIdentity,managedName,memberNumber,homeSiteId,const DeepCollectionEquality().hash(_managedAccess),claimedAt,joinedInto,origin,paymentTerms,paymentTermProfileId,system]);
}

@override
String toString() {
    return 'Member(id: $id, workspaceId: $workspaceId, userId: $userId, personId: $personId, preferredLocaleOverride: $preferredLocaleOverride, isAdmin: $isAdmin, isOwner: $isOwner, status: $status, subscriptionPct: $subscriptionPct, overagePolicy: $overagePolicy, isKiosk: $isKiosk, maxActiveReservations: $maxActiveReservations, maxSimultaneousReservations: $maxSimultaneousReservations, vatTreatment: $vatTreatment, vatExemptionReason: $vatExemptionReason, customerCapacity: $customerCapacity, einvoiceEndpointId: $einvoiceEndpointId, einvoiceEndpointScheme: $einvoiceEndpointScheme, billingSubdivision: $billingSubdivision, defaultPaymentMethod: $defaultPaymentMethod, oneTime: $oneTime, vatCheck: $vatCheck, canReserveLevel: $canReserveLevel, coOwner: $coOwner, joinedAt: $joinedAt, managedIdentity: $managedIdentity, managedName: $managedName, memberNumber: $memberNumber, homeSiteId: $homeSiteId, managedAccess: $managedAccess, claimedAt: $claimedAt, joinedInto: $joinedInto, origin: $origin, paymentTerms: $paymentTerms, paymentTermProfileId: $paymentTermProfileId, system: $system)';
}


}

/// @nodoc
abstract mixin class _$MemberCopyWith<$Res> implements $MemberCopyWith<$Res> {
  factory _$MemberCopyWith(_Member value, $Res Function(_Member) _then) = __$MemberCopyWithImpl;
@override @useResult
$Res call({
 String id, String workspaceId, String userId, String? personId, String? preferredLocaleOverride, bool isAdmin, bool isOwner, MemberStatus status, int subscriptionPct, OveragePolicy overagePolicy, bool isKiosk, int? maxActiveReservations, int? maxSimultaneousReservations, String vatTreatment, String vatExemptionReason, String? customerCapacity, String einvoiceEndpointId, String einvoiceEndpointScheme, String billingSubdivision, String? defaultPaymentMethod, bool oneTime, MemberVatCheck? vatCheck, bool canReserveLevel, CoOwnerStatus coOwner, DateTime? joinedAt, PersonalInfo managedIdentity, String managedName, String memberNumber, String? homeSiteId, Map<String, dynamic> managedAccess, DateTime? claimedAt, String? joinedInto, MemberOrigin origin, PaymentTerms? paymentTerms, String? paymentTermProfileId, SystemColumns system
});




}
/// @nodoc
class __$MemberCopyWithImpl<$Res>
    implements _$MemberCopyWith<$Res> {
  __$MemberCopyWithImpl(this._self, this._then);

  final _Member _self;
  final $Res Function(_Member) _then;

/// Create a copy of Member
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? workspaceId = null,Object? userId = null,Object? personId = freezed,Object? preferredLocaleOverride = freezed,Object? isAdmin = null,Object? isOwner = null,Object? status = null,Object? subscriptionPct = null,Object? overagePolicy = null,Object? isKiosk = null,Object? maxActiveReservations = freezed,Object? maxSimultaneousReservations = freezed,Object? vatTreatment = null,Object? vatExemptionReason = null,Object? customerCapacity = freezed,Object? einvoiceEndpointId = null,Object? einvoiceEndpointScheme = null,Object? billingSubdivision = null,Object? defaultPaymentMethod = freezed,Object? oneTime = null,Object? vatCheck = freezed,Object? canReserveLevel = null,Object? coOwner = null,Object? joinedAt = freezed,Object? managedIdentity = null,Object? managedName = null,Object? memberNumber = null,Object? homeSiteId = freezed,Object? managedAccess = null,Object? claimedAt = freezed,Object? joinedInto = freezed,Object? origin = null,Object? paymentTerms = freezed,Object? paymentTermProfileId = freezed,Object? system = null,}) {
  return _then(_Member(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,workspaceId: null == workspaceId ? _self.workspaceId : workspaceId // ignore: cast_nullable_to_non_nullable
as String,userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,personId: freezed == personId ? _self.personId : personId // ignore: cast_nullable_to_non_nullable
as String?,preferredLocaleOverride: freezed == preferredLocaleOverride ? _self.preferredLocaleOverride : preferredLocaleOverride // ignore: cast_nullable_to_non_nullable
as String?,isAdmin: null == isAdmin ? _self.isAdmin : isAdmin // ignore: cast_nullable_to_non_nullable
as bool,isOwner: null == isOwner ? _self.isOwner : isOwner // ignore: cast_nullable_to_non_nullable
as bool,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as MemberStatus,subscriptionPct: null == subscriptionPct ? _self.subscriptionPct : subscriptionPct // ignore: cast_nullable_to_non_nullable
as int,overagePolicy: null == overagePolicy ? _self.overagePolicy : overagePolicy // ignore: cast_nullable_to_non_nullable
as OveragePolicy,isKiosk: null == isKiosk ? _self.isKiosk : isKiosk // ignore: cast_nullable_to_non_nullable
as bool,maxActiveReservations: freezed == maxActiveReservations ? _self.maxActiveReservations : maxActiveReservations // ignore: cast_nullable_to_non_nullable
as int?,maxSimultaneousReservations: freezed == maxSimultaneousReservations ? _self.maxSimultaneousReservations : maxSimultaneousReservations // ignore: cast_nullable_to_non_nullable
as int?,vatTreatment: null == vatTreatment ? _self.vatTreatment : vatTreatment // ignore: cast_nullable_to_non_nullable
as String,vatExemptionReason: null == vatExemptionReason ? _self.vatExemptionReason : vatExemptionReason // ignore: cast_nullable_to_non_nullable
as String,customerCapacity: freezed == customerCapacity ? _self.customerCapacity : customerCapacity // ignore: cast_nullable_to_non_nullable
as String?,einvoiceEndpointId: null == einvoiceEndpointId ? _self.einvoiceEndpointId : einvoiceEndpointId // ignore: cast_nullable_to_non_nullable
as String,einvoiceEndpointScheme: null == einvoiceEndpointScheme ? _self.einvoiceEndpointScheme : einvoiceEndpointScheme // ignore: cast_nullable_to_non_nullable
as String,billingSubdivision: null == billingSubdivision ? _self.billingSubdivision : billingSubdivision // ignore: cast_nullable_to_non_nullable
as String,defaultPaymentMethod: freezed == defaultPaymentMethod ? _self.defaultPaymentMethod : defaultPaymentMethod // ignore: cast_nullable_to_non_nullable
as String?,oneTime: null == oneTime ? _self.oneTime : oneTime // ignore: cast_nullable_to_non_nullable
as bool,vatCheck: freezed == vatCheck ? _self.vatCheck : vatCheck // ignore: cast_nullable_to_non_nullable
as MemberVatCheck?,canReserveLevel: null == canReserveLevel ? _self.canReserveLevel : canReserveLevel // ignore: cast_nullable_to_non_nullable
as bool,coOwner: null == coOwner ? _self.coOwner : coOwner // ignore: cast_nullable_to_non_nullable
as CoOwnerStatus,joinedAt: freezed == joinedAt ? _self.joinedAt : joinedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,managedIdentity: null == managedIdentity ? _self.managedIdentity : managedIdentity // ignore: cast_nullable_to_non_nullable
as PersonalInfo,managedName: null == managedName ? _self.managedName : managedName // ignore: cast_nullable_to_non_nullable
as String,memberNumber: null == memberNumber ? _self.memberNumber : memberNumber // ignore: cast_nullable_to_non_nullable
as String,homeSiteId: freezed == homeSiteId ? _self.homeSiteId : homeSiteId // ignore: cast_nullable_to_non_nullable
as String?,managedAccess: null == managedAccess ? _self._managedAccess : managedAccess // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,claimedAt: freezed == claimedAt ? _self.claimedAt : claimedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,joinedInto: freezed == joinedInto ? _self.joinedInto : joinedInto // ignore: cast_nullable_to_non_nullable
as String?,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as MemberOrigin,paymentTerms: freezed == paymentTerms ? _self.paymentTerms : paymentTerms // ignore: cast_nullable_to_non_nullable
as PaymentTerms?,paymentTermProfileId: freezed == paymentTermProfileId ? _self.paymentTermProfileId : paymentTermProfileId // ignore: cast_nullable_to_non_nullable
as String?,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}


}

// dart format on
