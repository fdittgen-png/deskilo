// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'workspace.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$Workspace {

 String get id; String get name; String get countryCode; String get currencyCode; String get timezone; String get inviteCode;/// Per-workspace feature overrides (#146): WorkspaceFeature.name →
/// bool. Absent key = the feature's registry default (ON); resolve
/// with [resolveEnabledFeatures].
 Map<String, dynamic> get featureFlags;/// #513 — the role→permission matrix as stored: role wire name →
/// list of permission wire names. Absent role key = the defaults
/// (see workspace_permission.dart). Owners are never stored.
 Map<String, dynamic> get rolePermissions;/// #1289 — the workspace's colours as stored (`workspaces.branding`):
/// `seed_color` #RRGGBB, `office_palette` [#RRGGBB…], `seat_palette`
/// key. Empty for a workspace that chose nothing, which is almost all
/// of them; read through [WorkspaceBranding].
 Map<String, dynamic> get branding;/// Workspace-wide developer mode (#419, 0081): admin/owner-set,
/// applies to every member on every device (realtime-pushed).
/// Distinct from [environment] — this one only opens the e-invoice
/// TEST endpoints; a production space may legitimately use them
/// while rehearsing, and a development space is not sending real
/// documents anywhere at all.
 bool get devMode;/// #917 — whether this workspace is REAL. `'dev'` (the default, and
/// what every workspace that predates 0160 became) says it is a
/// place to try things out: the app says so on every screen and
/// every document it prints carries the development watermark.
/// `'prod'` is a deliberate statement by the owner that the
/// invoices leaving here are owed.
 String get environment;/// #987 — the pair this workspace belongs to: its dev and its prod
/// share it. Empty for a lone workspace.
 String get pairId;/// The workspace's network identity (`workspaces.network_id`): the
/// birth record `installation id:local id` the server stamped, unique
/// across installations, never updated. Empty for a row read from a
/// server that predates the column; the target then falls back to
/// `installation:workspace`.
 String get networkId;/// Owner-configured payment instructions (#155) as stored — decode
/// with [PaymentInstructions.fromDb]. Empty = none configured.
 Map<String, dynamic> get paymentInstructions;/// Owner-set WhatsApp group invite link (#231), shown to members in
/// the directory (#232); '' = no group configured. Shape-checked
/// against [WhatsappGroupRules.linkPrefix] (0029 column check).
 String get whatsappGroup;/// Postal address (0060): printed on invoices; owner-edited.
 String get address;/// LEGAL IDENTITY (0069) — what an EN 16931 e-invoice cannot omit.
/// [vatRegime] is the wire value of `VatRegime` (money domain) and
/// decides which of the two identifiers is required: category `E`
/// needs [vatId] (BR-E-02), category `O` needs [legalId] and must NOT
/// carry a VAT id at all (BR-O-02 / BR-CO-26).
 String get vatRegime;/// #3703 -- when the owner last confirmed [vatRegime] on its editor (the server's time); null: never confirmed,
/// so the regime is a value of the row, not a confirmed record of the business.
 DateTime? get vatRegimeConfirmedAt;/// The first day that is counted by the time booked on it, so that a whole day uses two half-days. The server
/// keeps it, nobody sets it; null from a server that does not know the rule: then a day counts as it did.
 DateTime? get wholeDayCountsTwoFrom;/// BT-31, the VAT identification number ('FR12345678901').
 String get vatId;/// BT-30, the company register identifier (SIREN/SIRET, HRB, CIF…).
 String get legalId;/// BT-120, why no VAT is charged, in the owner's own words. Category
/// `E` requires a reason; a VATEX code is added automatically where
/// the code lists have one.
 String get taxExemptionReason;/// Structured address parts (BT-35/37/38) beside [address], which
/// stays the free-text block the PDF letterhead prints.
 String get street; String get city; String get postalCode;/// The account VAT is booked to in the FEC export (0072); '' = the
/// French default 445710. Only the accounting export reads it — the
/// app books nothing itself.
 String get vatAccount;/// #3470 — the business's accounting journals as stored (`{role: {code,
/// label}}`); empty = the country add-on's defaults. Every accounting
/// export reads them through `accountingJournalsOf`.
 Map<String, Object?> get accountingJournals;/// The subscription tariff's VAT rate (#542, 0109) — fee bands and
/// overage tax at this rate; '' = the workspace default rate.
 String get subscriptionVatRateId;/// Desk fill opacity percentage (0040): 100 = solid (default), lower
/// makes desks translucent so a level's background photo shows through.
/// Clamped 20..100 by the column check.
 int get deskOpacity;/// Owner-configured invitation message template (0049) with {tag}
/// placeholders (see [InvitationTags]); '' = use the app's localized
/// default message. Max length enforced by the column check.
 String get invitationTemplate;/// Legal invoice mentions (0094) — legal form, trade register,
/// payment terms, penalty/indemnity/escompte clauses, insurance and
/// special mentions. Raw jsonb; typed access via InvoiceLegal.
 Map<String, dynamic> get invoiceLegal;/// The workspace's own language (0096, e.g. 'fr'); '' = unset →
/// the sender's app language. Invitations default to it, and it is the
/// business's document language (#3850).
 String get defaultLocale;/// #3850 (0753) -- false while the document language the server gave a
/// business of a country with several shipped languages waits for an
/// administrator to confirm it; saving the language confirms it.
 bool get documentLanguageConfirmed;/// #3852 (0768) -- the paper the business's documents are printed on,
/// 'A4' or 'Letter'; null follows its country.
 String? get paper;/// Per-locale CUSTOM invitation templates (0096): language code →
/// template. Absent key → legacy [invitationTemplate] → built-in.
 Map<String, dynamic> get invitationTemplates;/// #992 — the server's stamp on this row.
 SystemColumns get system;
/// Create a copy of Workspace
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WorkspaceCopyWith<Workspace> get copyWith => _$WorkspaceCopyWithImpl<Workspace>(this as Workspace, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as Workspace;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Workspace&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.countryCode, _this.countryCode) || other.countryCode == _this.countryCode)&&(identical(other.currencyCode, _this.currencyCode) || other.currencyCode == _this.currencyCode)&&(identical(other.timezone, _this.timezone) || other.timezone == _this.timezone)&&(identical(other.inviteCode, _this.inviteCode) || other.inviteCode == _this.inviteCode)&&const DeepCollectionEquality().equals(other.featureFlags, _this.featureFlags)&&const DeepCollectionEquality().equals(other.rolePermissions, _this.rolePermissions)&&const DeepCollectionEquality().equals(other.branding, _this.branding)&&(identical(other.devMode, _this.devMode) || other.devMode == _this.devMode)&&(identical(other.environment, _this.environment) || other.environment == _this.environment)&&(identical(other.pairId, _this.pairId) || other.pairId == _this.pairId)&&(identical(other.networkId, _this.networkId) || other.networkId == _this.networkId)&&const DeepCollectionEquality().equals(other.paymentInstructions, _this.paymentInstructions)&&(identical(other.whatsappGroup, _this.whatsappGroup) || other.whatsappGroup == _this.whatsappGroup)&&(identical(other.address, _this.address) || other.address == _this.address)&&(identical(other.vatRegime, _this.vatRegime) || other.vatRegime == _this.vatRegime)&&(identical(other.vatRegimeConfirmedAt, _this.vatRegimeConfirmedAt) || other.vatRegimeConfirmedAt == _this.vatRegimeConfirmedAt)&&(identical(other.wholeDayCountsTwoFrom, _this.wholeDayCountsTwoFrom) || other.wholeDayCountsTwoFrom == _this.wholeDayCountsTwoFrom)&&(identical(other.vatId, _this.vatId) || other.vatId == _this.vatId)&&(identical(other.legalId, _this.legalId) || other.legalId == _this.legalId)&&(identical(other.taxExemptionReason, _this.taxExemptionReason) || other.taxExemptionReason == _this.taxExemptionReason)&&(identical(other.street, _this.street) || other.street == _this.street)&&(identical(other.city, _this.city) || other.city == _this.city)&&(identical(other.postalCode, _this.postalCode) || other.postalCode == _this.postalCode)&&(identical(other.vatAccount, _this.vatAccount) || other.vatAccount == _this.vatAccount)&&const DeepCollectionEquality().equals(other.accountingJournals, _this.accountingJournals)&&(identical(other.subscriptionVatRateId, _this.subscriptionVatRateId) || other.subscriptionVatRateId == _this.subscriptionVatRateId)&&(identical(other.deskOpacity, _this.deskOpacity) || other.deskOpacity == _this.deskOpacity)&&(identical(other.invitationTemplate, _this.invitationTemplate) || other.invitationTemplate == _this.invitationTemplate)&&const DeepCollectionEquality().equals(other.invoiceLegal, _this.invoiceLegal)&&(identical(other.defaultLocale, _this.defaultLocale) || other.defaultLocale == _this.defaultLocale)&&(identical(other.documentLanguageConfirmed, _this.documentLanguageConfirmed) || other.documentLanguageConfirmed == _this.documentLanguageConfirmed)&&(identical(other.paper, _this.paper) || other.paper == _this.paper)&&const DeepCollectionEquality().equals(other.invitationTemplates, _this.invitationTemplates)&&(identical(other.system, _this.system) || other.system == _this.system));
}


@override
int get hashCode {
  final _this = this as Workspace;
  return Object.hashAll([runtimeType,_this.id,_this.name,_this.countryCode,_this.currencyCode,_this.timezone,_this.inviteCode,const DeepCollectionEquality().hash(_this.featureFlags),const DeepCollectionEquality().hash(_this.rolePermissions),const DeepCollectionEquality().hash(_this.branding),_this.devMode,_this.environment,_this.pairId,_this.networkId,const DeepCollectionEquality().hash(_this.paymentInstructions),_this.whatsappGroup,_this.address,_this.vatRegime,_this.vatRegimeConfirmedAt,_this.wholeDayCountsTwoFrom,_this.vatId,_this.legalId,_this.taxExemptionReason,_this.street,_this.city,_this.postalCode,_this.vatAccount,const DeepCollectionEquality().hash(_this.accountingJournals),_this.subscriptionVatRateId,_this.deskOpacity,_this.invitationTemplate,const DeepCollectionEquality().hash(_this.invoiceLegal),_this.defaultLocale,_this.documentLanguageConfirmed,_this.paper,const DeepCollectionEquality().hash(_this.invitationTemplates),_this.system]);
}

@override
String toString() {
  final _this = this as Workspace;
  return 'Workspace(id: ${_this.id}, name: ${_this.name}, countryCode: ${_this.countryCode}, currencyCode: ${_this.currencyCode}, timezone: ${_this.timezone}, inviteCode: ${_this.inviteCode}, featureFlags: ${_this.featureFlags}, rolePermissions: ${_this.rolePermissions}, branding: ${_this.branding}, devMode: ${_this.devMode}, environment: ${_this.environment}, pairId: ${_this.pairId}, networkId: ${_this.networkId}, paymentInstructions: ${_this.paymentInstructions}, whatsappGroup: ${_this.whatsappGroup}, address: ${_this.address}, vatRegime: ${_this.vatRegime}, vatRegimeConfirmedAt: ${_this.vatRegimeConfirmedAt}, wholeDayCountsTwoFrom: ${_this.wholeDayCountsTwoFrom}, vatId: ${_this.vatId}, legalId: ${_this.legalId}, taxExemptionReason: ${_this.taxExemptionReason}, street: ${_this.street}, city: ${_this.city}, postalCode: ${_this.postalCode}, vatAccount: ${_this.vatAccount}, accountingJournals: ${_this.accountingJournals}, subscriptionVatRateId: ${_this.subscriptionVatRateId}, deskOpacity: ${_this.deskOpacity}, invitationTemplate: ${_this.invitationTemplate}, invoiceLegal: ${_this.invoiceLegal}, defaultLocale: ${_this.defaultLocale}, documentLanguageConfirmed: ${_this.documentLanguageConfirmed}, paper: ${_this.paper}, invitationTemplates: ${_this.invitationTemplates}, system: ${_this.system})';
}


}

/// @nodoc
abstract mixin class $WorkspaceCopyWith<$Res>  {
  factory $WorkspaceCopyWith(Workspace value, $Res Function(Workspace) _then) = _$WorkspaceCopyWithImpl;
@useResult
$Res call({
 String id, String name, String countryCode, String currencyCode, String timezone, String inviteCode, Map<String, dynamic> featureFlags, Map<String, dynamic> rolePermissions, Map<String, dynamic> branding, bool devMode, String environment, String pairId, String networkId, Map<String, dynamic> paymentInstructions, String whatsappGroup, String address, String vatRegime, DateTime? vatRegimeConfirmedAt, DateTime? wholeDayCountsTwoFrom, String vatId, String legalId, String taxExemptionReason, String street, String city, String postalCode, String vatAccount, Map<String, Object?> accountingJournals, String subscriptionVatRateId, int deskOpacity, String invitationTemplate, Map<String, dynamic> invoiceLegal, String defaultLocale, bool documentLanguageConfirmed, String? paper, Map<String, dynamic> invitationTemplates, SystemColumns system
});




}
/// @nodoc
class _$WorkspaceCopyWithImpl<$Res>
    implements $WorkspaceCopyWith<$Res> {
  _$WorkspaceCopyWithImpl(this._self, this._then);

  final Workspace _self;
  final $Res Function(Workspace) _then;

/// Create a copy of Workspace
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? countryCode = null,Object? currencyCode = null,Object? timezone = null,Object? inviteCode = null,Object? featureFlags = null,Object? rolePermissions = null,Object? branding = null,Object? devMode = null,Object? environment = null,Object? pairId = null,Object? networkId = null,Object? paymentInstructions = null,Object? whatsappGroup = null,Object? address = null,Object? vatRegime = null,Object? vatRegimeConfirmedAt = freezed,Object? wholeDayCountsTwoFrom = freezed,Object? vatId = null,Object? legalId = null,Object? taxExemptionReason = null,Object? street = null,Object? city = null,Object? postalCode = null,Object? vatAccount = null,Object? accountingJournals = null,Object? subscriptionVatRateId = null,Object? deskOpacity = null,Object? invitationTemplate = null,Object? invoiceLegal = null,Object? defaultLocale = null,Object? documentLanguageConfirmed = null,Object? paper = freezed,Object? invitationTemplates = null,Object? system = null,}) {
  return _then(Workspace(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,countryCode: null == countryCode ? _self.countryCode : countryCode // ignore: cast_nullable_to_non_nullable
as String,currencyCode: null == currencyCode ? _self.currencyCode : currencyCode // ignore: cast_nullable_to_non_nullable
as String,timezone: null == timezone ? _self.timezone : timezone // ignore: cast_nullable_to_non_nullable
as String,inviteCode: null == inviteCode ? _self.inviteCode : inviteCode // ignore: cast_nullable_to_non_nullable
as String,featureFlags: null == featureFlags ? _self.featureFlags : featureFlags // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,rolePermissions: null == rolePermissions ? _self.rolePermissions : rolePermissions // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,branding: null == branding ? _self.branding : branding // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,devMode: null == devMode ? _self.devMode : devMode // ignore: cast_nullable_to_non_nullable
as bool,environment: null == environment ? _self.environment : environment // ignore: cast_nullable_to_non_nullable
as String,pairId: null == pairId ? _self.pairId : pairId // ignore: cast_nullable_to_non_nullable
as String,networkId: null == networkId ? _self.networkId : networkId // ignore: cast_nullable_to_non_nullable
as String,paymentInstructions: null == paymentInstructions ? _self.paymentInstructions : paymentInstructions // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,whatsappGroup: null == whatsappGroup ? _self.whatsappGroup : whatsappGroup // ignore: cast_nullable_to_non_nullable
as String,address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,vatRegime: null == vatRegime ? _self.vatRegime : vatRegime // ignore: cast_nullable_to_non_nullable
as String,vatRegimeConfirmedAt: freezed == vatRegimeConfirmedAt ? _self.vatRegimeConfirmedAt : vatRegimeConfirmedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,wholeDayCountsTwoFrom: freezed == wholeDayCountsTwoFrom ? _self.wholeDayCountsTwoFrom : wholeDayCountsTwoFrom // ignore: cast_nullable_to_non_nullable
as DateTime?,vatId: null == vatId ? _self.vatId : vatId // ignore: cast_nullable_to_non_nullable
as String,legalId: null == legalId ? _self.legalId : legalId // ignore: cast_nullable_to_non_nullable
as String,taxExemptionReason: null == taxExemptionReason ? _self.taxExemptionReason : taxExemptionReason // ignore: cast_nullable_to_non_nullable
as String,street: null == street ? _self.street : street // ignore: cast_nullable_to_non_nullable
as String,city: null == city ? _self.city : city // ignore: cast_nullable_to_non_nullable
as String,postalCode: null == postalCode ? _self.postalCode : postalCode // ignore: cast_nullable_to_non_nullable
as String,vatAccount: null == vatAccount ? _self.vatAccount : vatAccount // ignore: cast_nullable_to_non_nullable
as String,accountingJournals: null == accountingJournals ? _self.accountingJournals : accountingJournals // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>,subscriptionVatRateId: null == subscriptionVatRateId ? _self.subscriptionVatRateId : subscriptionVatRateId // ignore: cast_nullable_to_non_nullable
as String,deskOpacity: null == deskOpacity ? _self.deskOpacity : deskOpacity // ignore: cast_nullable_to_non_nullable
as int,invitationTemplate: null == invitationTemplate ? _self.invitationTemplate : invitationTemplate // ignore: cast_nullable_to_non_nullable
as String,invoiceLegal: null == invoiceLegal ? _self.invoiceLegal : invoiceLegal // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,defaultLocale: null == defaultLocale ? _self.defaultLocale : defaultLocale // ignore: cast_nullable_to_non_nullable
as String,documentLanguageConfirmed: null == documentLanguageConfirmed ? _self.documentLanguageConfirmed : documentLanguageConfirmed // ignore: cast_nullable_to_non_nullable
as bool,paper: freezed == paper ? _self.paper : paper // ignore: cast_nullable_to_non_nullable
as String?,invitationTemplates: null == invitationTemplates ? _self.invitationTemplates : invitationTemplates // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}

}


/// Adds pattern-matching-related methods to [Workspace].
extension WorkspacePatterns on Workspace {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Workspace value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Workspace() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Workspace value)  $default,){
final _that = this;
switch (_that) {
case _Workspace():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Workspace value)?  $default,){
final _that = this;
switch (_that) {
case _Workspace() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String countryCode,  String currencyCode,  String timezone,  String inviteCode,  Map<String, dynamic> featureFlags,  Map<String, dynamic> rolePermissions,  Map<String, dynamic> branding,  bool devMode,  String environment,  String pairId,  String networkId,  Map<String, dynamic> paymentInstructions,  String whatsappGroup,  String address,  String vatRegime,  DateTime? vatRegimeConfirmedAt,  DateTime? wholeDayCountsTwoFrom,  String vatId,  String legalId,  String taxExemptionReason,  String street,  String city,  String postalCode,  String vatAccount,  Map<String, Object?> accountingJournals,  String subscriptionVatRateId,  int deskOpacity,  String invitationTemplate,  Map<String, dynamic> invoiceLegal,  String defaultLocale,  bool documentLanguageConfirmed,  String? paper,  Map<String, dynamic> invitationTemplates,  SystemColumns system)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Workspace() when $default != null:
return $default(_that.id,_that.name,_that.countryCode,_that.currencyCode,_that.timezone,_that.inviteCode,_that.featureFlags,_that.rolePermissions,_that.branding,_that.devMode,_that.environment,_that.pairId,_that.networkId,_that.paymentInstructions,_that.whatsappGroup,_that.address,_that.vatRegime,_that.vatRegimeConfirmedAt,_that.wholeDayCountsTwoFrom,_that.vatId,_that.legalId,_that.taxExemptionReason,_that.street,_that.city,_that.postalCode,_that.vatAccount,_that.accountingJournals,_that.subscriptionVatRateId,_that.deskOpacity,_that.invitationTemplate,_that.invoiceLegal,_that.defaultLocale,_that.documentLanguageConfirmed,_that.paper,_that.invitationTemplates,_that.system);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String countryCode,  String currencyCode,  String timezone,  String inviteCode,  Map<String, dynamic> featureFlags,  Map<String, dynamic> rolePermissions,  Map<String, dynamic> branding,  bool devMode,  String environment,  String pairId,  String networkId,  Map<String, dynamic> paymentInstructions,  String whatsappGroup,  String address,  String vatRegime,  DateTime? vatRegimeConfirmedAt,  DateTime? wholeDayCountsTwoFrom,  String vatId,  String legalId,  String taxExemptionReason,  String street,  String city,  String postalCode,  String vatAccount,  Map<String, Object?> accountingJournals,  String subscriptionVatRateId,  int deskOpacity,  String invitationTemplate,  Map<String, dynamic> invoiceLegal,  String defaultLocale,  bool documentLanguageConfirmed,  String? paper,  Map<String, dynamic> invitationTemplates,  SystemColumns system)  $default,) {final _that = this;
switch (_that) {
case _Workspace():
return $default(_that.id,_that.name,_that.countryCode,_that.currencyCode,_that.timezone,_that.inviteCode,_that.featureFlags,_that.rolePermissions,_that.branding,_that.devMode,_that.environment,_that.pairId,_that.networkId,_that.paymentInstructions,_that.whatsappGroup,_that.address,_that.vatRegime,_that.vatRegimeConfirmedAt,_that.wholeDayCountsTwoFrom,_that.vatId,_that.legalId,_that.taxExemptionReason,_that.street,_that.city,_that.postalCode,_that.vatAccount,_that.accountingJournals,_that.subscriptionVatRateId,_that.deskOpacity,_that.invitationTemplate,_that.invoiceLegal,_that.defaultLocale,_that.documentLanguageConfirmed,_that.paper,_that.invitationTemplates,_that.system);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String countryCode,  String currencyCode,  String timezone,  String inviteCode,  Map<String, dynamic> featureFlags,  Map<String, dynamic> rolePermissions,  Map<String, dynamic> branding,  bool devMode,  String environment,  String pairId,  String networkId,  Map<String, dynamic> paymentInstructions,  String whatsappGroup,  String address,  String vatRegime,  DateTime? vatRegimeConfirmedAt,  DateTime? wholeDayCountsTwoFrom,  String vatId,  String legalId,  String taxExemptionReason,  String street,  String city,  String postalCode,  String vatAccount,  Map<String, Object?> accountingJournals,  String subscriptionVatRateId,  int deskOpacity,  String invitationTemplate,  Map<String, dynamic> invoiceLegal,  String defaultLocale,  bool documentLanguageConfirmed,  String? paper,  Map<String, dynamic> invitationTemplates,  SystemColumns system)?  $default,) {final _that = this;
switch (_that) {
case _Workspace() when $default != null:
return $default(_that.id,_that.name,_that.countryCode,_that.currencyCode,_that.timezone,_that.inviteCode,_that.featureFlags,_that.rolePermissions,_that.branding,_that.devMode,_that.environment,_that.pairId,_that.networkId,_that.paymentInstructions,_that.whatsappGroup,_that.address,_that.vatRegime,_that.vatRegimeConfirmedAt,_that.wholeDayCountsTwoFrom,_that.vatId,_that.legalId,_that.taxExemptionReason,_that.street,_that.city,_that.postalCode,_that.vatAccount,_that.accountingJournals,_that.subscriptionVatRateId,_that.deskOpacity,_that.invitationTemplate,_that.invoiceLegal,_that.defaultLocale,_that.documentLanguageConfirmed,_that.paper,_that.invitationTemplates,_that.system);case _:
  return null;

}
}

}

/// @nodoc


class _Workspace extends Workspace {
  const _Workspace({required this.id, required this.name, required this.countryCode, required this.currencyCode, required this.timezone, required this.inviteCode,  Map<String, dynamic> featureFlags = const <String, dynamic>{},  Map<String, dynamic> rolePermissions = const <String, dynamic>{},  Map<String, dynamic> branding = const <String, dynamic>{}, this.devMode = false, this.environment = 'dev', this.pairId = '', this.networkId = '',  Map<String, dynamic> paymentInstructions = const <String, dynamic>{}, this.whatsappGroup = '', this.address = '', this.vatRegime = 'not_subject', this.vatRegimeConfirmedAt, this.wholeDayCountsTwoFrom, this.vatId = '', this.legalId = '', this.taxExemptionReason = '', this.street = '', this.city = '', this.postalCode = '', this.vatAccount = '',  Map<String, Object?> accountingJournals = const {}, this.subscriptionVatRateId = '', this.deskOpacity = 100, this.invitationTemplate = '',  Map<String, dynamic> invoiceLegal = const <String, dynamic>{}, this.defaultLocale = '', this.documentLanguageConfirmed = true, this.paper,  Map<String, dynamic> invitationTemplates = const <String, dynamic>{}, this.system = SystemColumns.none}): _featureFlags = featureFlags,_rolePermissions = rolePermissions,_branding = branding,_paymentInstructions = paymentInstructions,_accountingJournals = accountingJournals,_invoiceLegal = invoiceLegal,_invitationTemplates = invitationTemplates,super._();
  

@override final  String id;
@override final  String name;
@override final  String countryCode;
@override final  String currencyCode;
@override final  String timezone;
@override final  String inviteCode;
/// Per-workspace feature overrides (#146): WorkspaceFeature.name →
/// bool. Absent key = the feature's registry default (ON); resolve
/// with [resolveEnabledFeatures].
 final  Map<String, dynamic> _featureFlags;
/// Per-workspace feature overrides (#146): WorkspaceFeature.name →
/// bool. Absent key = the feature's registry default (ON); resolve
/// with [resolveEnabledFeatures].
@override@JsonKey() Map<String, dynamic> get featureFlags {
  if (_featureFlags is EqualUnmodifiableMapView) return _featureFlags;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_featureFlags);
}

/// #513 — the role→permission matrix as stored: role wire name →
/// list of permission wire names. Absent role key = the defaults
/// (see workspace_permission.dart). Owners are never stored.
 final  Map<String, dynamic> _rolePermissions;
/// #513 — the role→permission matrix as stored: role wire name →
/// list of permission wire names. Absent role key = the defaults
/// (see workspace_permission.dart). Owners are never stored.
@override@JsonKey() Map<String, dynamic> get rolePermissions {
  if (_rolePermissions is EqualUnmodifiableMapView) return _rolePermissions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_rolePermissions);
}

/// #1289 — the workspace's colours as stored (`workspaces.branding`):
/// `seed_color` #RRGGBB, `office_palette` [#RRGGBB…], `seat_palette`
/// key. Empty for a workspace that chose nothing, which is almost all
/// of them; read through [WorkspaceBranding].
 final  Map<String, dynamic> _branding;
/// #1289 — the workspace's colours as stored (`workspaces.branding`):
/// `seed_color` #RRGGBB, `office_palette` [#RRGGBB…], `seat_palette`
/// key. Empty for a workspace that chose nothing, which is almost all
/// of them; read through [WorkspaceBranding].
@override@JsonKey() Map<String, dynamic> get branding {
  if (_branding is EqualUnmodifiableMapView) return _branding;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_branding);
}

/// Workspace-wide developer mode (#419, 0081): admin/owner-set,
/// applies to every member on every device (realtime-pushed).
/// Distinct from [environment] — this one only opens the e-invoice
/// TEST endpoints; a production space may legitimately use them
/// while rehearsing, and a development space is not sending real
/// documents anywhere at all.
@override@JsonKey() final  bool devMode;
/// #917 — whether this workspace is REAL. `'dev'` (the default, and
/// what every workspace that predates 0160 became) says it is a
/// place to try things out: the app says so on every screen and
/// every document it prints carries the development watermark.
/// `'prod'` is a deliberate statement by the owner that the
/// invoices leaving here are owed.
@override@JsonKey() final  String environment;
/// #987 — the pair this workspace belongs to: its dev and its prod
/// share it. Empty for a lone workspace.
@override@JsonKey() final  String pairId;
/// The workspace's network identity (`workspaces.network_id`): the
/// birth record `installation id:local id` the server stamped, unique
/// across installations, never updated. Empty for a row read from a
/// server that predates the column; the target then falls back to
/// `installation:workspace`.
@override@JsonKey() final  String networkId;
/// Owner-configured payment instructions (#155) as stored — decode
/// with [PaymentInstructions.fromDb]. Empty = none configured.
 final  Map<String, dynamic> _paymentInstructions;
/// Owner-configured payment instructions (#155) as stored — decode
/// with [PaymentInstructions.fromDb]. Empty = none configured.
@override@JsonKey() Map<String, dynamic> get paymentInstructions {
  if (_paymentInstructions is EqualUnmodifiableMapView) return _paymentInstructions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_paymentInstructions);
}

/// Owner-set WhatsApp group invite link (#231), shown to members in
/// the directory (#232); '' = no group configured. Shape-checked
/// against [WhatsappGroupRules.linkPrefix] (0029 column check).
@override@JsonKey() final  String whatsappGroup;
/// Postal address (0060): printed on invoices; owner-edited.
@override@JsonKey() final  String address;
/// LEGAL IDENTITY (0069) — what an EN 16931 e-invoice cannot omit.
/// [vatRegime] is the wire value of `VatRegime` (money domain) and
/// decides which of the two identifiers is required: category `E`
/// needs [vatId] (BR-E-02), category `O` needs [legalId] and must NOT
/// carry a VAT id at all (BR-O-02 / BR-CO-26).
@override@JsonKey() final  String vatRegime;
/// #3703 -- when the owner last confirmed [vatRegime] on its editor (the server's time); null: never confirmed,
/// so the regime is a value of the row, not a confirmed record of the business.
@override final  DateTime? vatRegimeConfirmedAt;
/// The first day that is counted by the time booked on it, so that a whole day uses two half-days. The server
/// keeps it, nobody sets it; null from a server that does not know the rule: then a day counts as it did.
@override final  DateTime? wholeDayCountsTwoFrom;
/// BT-31, the VAT identification number ('FR12345678901').
@override@JsonKey() final  String vatId;
/// BT-30, the company register identifier (SIREN/SIRET, HRB, CIF…).
@override@JsonKey() final  String legalId;
/// BT-120, why no VAT is charged, in the owner's own words. Category
/// `E` requires a reason; a VATEX code is added automatically where
/// the code lists have one.
@override@JsonKey() final  String taxExemptionReason;
/// Structured address parts (BT-35/37/38) beside [address], which
/// stays the free-text block the PDF letterhead prints.
@override@JsonKey() final  String street;
@override@JsonKey() final  String city;
@override@JsonKey() final  String postalCode;
/// The account VAT is booked to in the FEC export (0072); '' = the
/// French default 445710. Only the accounting export reads it — the
/// app books nothing itself.
@override@JsonKey() final  String vatAccount;
/// #3470 — the business's accounting journals as stored (`{role: {code,
/// label}}`); empty = the country add-on's defaults. Every accounting
/// export reads them through `accountingJournalsOf`.
 final  Map<String, Object?> _accountingJournals;
/// #3470 — the business's accounting journals as stored (`{role: {code,
/// label}}`); empty = the country add-on's defaults. Every accounting
/// export reads them through `accountingJournalsOf`.
@override@JsonKey() Map<String, Object?> get accountingJournals {
  if (_accountingJournals is EqualUnmodifiableMapView) return _accountingJournals;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_accountingJournals);
}

/// The subscription tariff's VAT rate (#542, 0109) — fee bands and
/// overage tax at this rate; '' = the workspace default rate.
@override@JsonKey() final  String subscriptionVatRateId;
/// Desk fill opacity percentage (0040): 100 = solid (default), lower
/// makes desks translucent so a level's background photo shows through.
/// Clamped 20..100 by the column check.
@override@JsonKey() final  int deskOpacity;
/// Owner-configured invitation message template (0049) with {tag}
/// placeholders (see [InvitationTags]); '' = use the app's localized
/// default message. Max length enforced by the column check.
@override@JsonKey() final  String invitationTemplate;
/// Legal invoice mentions (0094) — legal form, trade register,
/// payment terms, penalty/indemnity/escompte clauses, insurance and
/// special mentions. Raw jsonb; typed access via InvoiceLegal.
 final  Map<String, dynamic> _invoiceLegal;
/// Legal invoice mentions (0094) — legal form, trade register,
/// payment terms, penalty/indemnity/escompte clauses, insurance and
/// special mentions. Raw jsonb; typed access via InvoiceLegal.
@override@JsonKey() Map<String, dynamic> get invoiceLegal {
  if (_invoiceLegal is EqualUnmodifiableMapView) return _invoiceLegal;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_invoiceLegal);
}

/// The workspace's own language (0096, e.g. 'fr'); '' = unset →
/// the sender's app language. Invitations default to it, and it is the
/// business's document language (#3850).
@override@JsonKey() final  String defaultLocale;
/// #3850 (0753) -- false while the document language the server gave a
/// business of a country with several shipped languages waits for an
/// administrator to confirm it; saving the language confirms it.
@override@JsonKey() final  bool documentLanguageConfirmed;
/// #3852 (0768) -- the paper the business's documents are printed on,
/// 'A4' or 'Letter'; null follows its country.
@override final  String? paper;
/// Per-locale CUSTOM invitation templates (0096): language code →
/// template. Absent key → legacy [invitationTemplate] → built-in.
 final  Map<String, dynamic> _invitationTemplates;
/// Per-locale CUSTOM invitation templates (0096): language code →
/// template. Absent key → legacy [invitationTemplate] → built-in.
@override@JsonKey() Map<String, dynamic> get invitationTemplates {
  if (_invitationTemplates is EqualUnmodifiableMapView) return _invitationTemplates;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_invitationTemplates);
}

/// #992 — the server's stamp on this row.
@override@JsonKey() final  SystemColumns system;

/// Create a copy of Workspace
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$WorkspaceCopyWith<_Workspace> get copyWith => __$WorkspaceCopyWithImpl<_Workspace>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Workspace&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.countryCode, countryCode) || other.countryCode == countryCode)&&(identical(other.currencyCode, currencyCode) || other.currencyCode == currencyCode)&&(identical(other.timezone, timezone) || other.timezone == timezone)&&(identical(other.inviteCode, inviteCode) || other.inviteCode == inviteCode)&&const DeepCollectionEquality().equals(other.featureFlags, _featureFlags)&&const DeepCollectionEquality().equals(other.rolePermissions, _rolePermissions)&&const DeepCollectionEquality().equals(other.branding, _branding)&&(identical(other.devMode, devMode) || other.devMode == devMode)&&(identical(other.environment, environment) || other.environment == environment)&&(identical(other.pairId, pairId) || other.pairId == pairId)&&(identical(other.networkId, networkId) || other.networkId == networkId)&&const DeepCollectionEquality().equals(other.paymentInstructions, _paymentInstructions)&&(identical(other.whatsappGroup, whatsappGroup) || other.whatsappGroup == whatsappGroup)&&(identical(other.address, address) || other.address == address)&&(identical(other.vatRegime, vatRegime) || other.vatRegime == vatRegime)&&(identical(other.vatRegimeConfirmedAt, vatRegimeConfirmedAt) || other.vatRegimeConfirmedAt == vatRegimeConfirmedAt)&&(identical(other.wholeDayCountsTwoFrom, wholeDayCountsTwoFrom) || other.wholeDayCountsTwoFrom == wholeDayCountsTwoFrom)&&(identical(other.vatId, vatId) || other.vatId == vatId)&&(identical(other.legalId, legalId) || other.legalId == legalId)&&(identical(other.taxExemptionReason, taxExemptionReason) || other.taxExemptionReason == taxExemptionReason)&&(identical(other.street, street) || other.street == street)&&(identical(other.city, city) || other.city == city)&&(identical(other.postalCode, postalCode) || other.postalCode == postalCode)&&(identical(other.vatAccount, vatAccount) || other.vatAccount == vatAccount)&&const DeepCollectionEquality().equals(other.accountingJournals, _accountingJournals)&&(identical(other.subscriptionVatRateId, subscriptionVatRateId) || other.subscriptionVatRateId == subscriptionVatRateId)&&(identical(other.deskOpacity, deskOpacity) || other.deskOpacity == deskOpacity)&&(identical(other.invitationTemplate, invitationTemplate) || other.invitationTemplate == invitationTemplate)&&const DeepCollectionEquality().equals(other.invoiceLegal, _invoiceLegal)&&(identical(other.defaultLocale, defaultLocale) || other.defaultLocale == defaultLocale)&&(identical(other.documentLanguageConfirmed, documentLanguageConfirmed) || other.documentLanguageConfirmed == documentLanguageConfirmed)&&(identical(other.paper, paper) || other.paper == paper)&&const DeepCollectionEquality().equals(other.invitationTemplates, _invitationTemplates)&&(identical(other.system, system) || other.system == system));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,id,name,countryCode,currencyCode,timezone,inviteCode,const DeepCollectionEquality().hash(_featureFlags),const DeepCollectionEquality().hash(_rolePermissions),const DeepCollectionEquality().hash(_branding),devMode,environment,pairId,networkId,const DeepCollectionEquality().hash(_paymentInstructions),whatsappGroup,address,vatRegime,vatRegimeConfirmedAt,wholeDayCountsTwoFrom,vatId,legalId,taxExemptionReason,street,city,postalCode,vatAccount,const DeepCollectionEquality().hash(_accountingJournals),subscriptionVatRateId,deskOpacity,invitationTemplate,const DeepCollectionEquality().hash(_invoiceLegal),defaultLocale,documentLanguageConfirmed,paper,const DeepCollectionEquality().hash(_invitationTemplates),system]);
}

@override
String toString() {
    return 'Workspace(id: $id, name: $name, countryCode: $countryCode, currencyCode: $currencyCode, timezone: $timezone, inviteCode: $inviteCode, featureFlags: $featureFlags, rolePermissions: $rolePermissions, branding: $branding, devMode: $devMode, environment: $environment, pairId: $pairId, networkId: $networkId, paymentInstructions: $paymentInstructions, whatsappGroup: $whatsappGroup, address: $address, vatRegime: $vatRegime, vatRegimeConfirmedAt: $vatRegimeConfirmedAt, wholeDayCountsTwoFrom: $wholeDayCountsTwoFrom, vatId: $vatId, legalId: $legalId, taxExemptionReason: $taxExemptionReason, street: $street, city: $city, postalCode: $postalCode, vatAccount: $vatAccount, accountingJournals: $accountingJournals, subscriptionVatRateId: $subscriptionVatRateId, deskOpacity: $deskOpacity, invitationTemplate: $invitationTemplate, invoiceLegal: $invoiceLegal, defaultLocale: $defaultLocale, documentLanguageConfirmed: $documentLanguageConfirmed, paper: $paper, invitationTemplates: $invitationTemplates, system: $system)';
}


}

/// @nodoc
abstract mixin class _$WorkspaceCopyWith<$Res> implements $WorkspaceCopyWith<$Res> {
  factory _$WorkspaceCopyWith(_Workspace value, $Res Function(_Workspace) _then) = __$WorkspaceCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String countryCode, String currencyCode, String timezone, String inviteCode, Map<String, dynamic> featureFlags, Map<String, dynamic> rolePermissions, Map<String, dynamic> branding, bool devMode, String environment, String pairId, String networkId, Map<String, dynamic> paymentInstructions, String whatsappGroup, String address, String vatRegime, DateTime? vatRegimeConfirmedAt, DateTime? wholeDayCountsTwoFrom, String vatId, String legalId, String taxExemptionReason, String street, String city, String postalCode, String vatAccount, Map<String, Object?> accountingJournals, String subscriptionVatRateId, int deskOpacity, String invitationTemplate, Map<String, dynamic> invoiceLegal, String defaultLocale, bool documentLanguageConfirmed, String? paper, Map<String, dynamic> invitationTemplates, SystemColumns system
});




}
/// @nodoc
class __$WorkspaceCopyWithImpl<$Res>
    implements _$WorkspaceCopyWith<$Res> {
  __$WorkspaceCopyWithImpl(this._self, this._then);

  final _Workspace _self;
  final $Res Function(_Workspace) _then;

/// Create a copy of Workspace
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? countryCode = null,Object? currencyCode = null,Object? timezone = null,Object? inviteCode = null,Object? featureFlags = null,Object? rolePermissions = null,Object? branding = null,Object? devMode = null,Object? environment = null,Object? pairId = null,Object? networkId = null,Object? paymentInstructions = null,Object? whatsappGroup = null,Object? address = null,Object? vatRegime = null,Object? vatRegimeConfirmedAt = freezed,Object? wholeDayCountsTwoFrom = freezed,Object? vatId = null,Object? legalId = null,Object? taxExemptionReason = null,Object? street = null,Object? city = null,Object? postalCode = null,Object? vatAccount = null,Object? accountingJournals = null,Object? subscriptionVatRateId = null,Object? deskOpacity = null,Object? invitationTemplate = null,Object? invoiceLegal = null,Object? defaultLocale = null,Object? documentLanguageConfirmed = null,Object? paper = freezed,Object? invitationTemplates = null,Object? system = null,}) {
  return _then(_Workspace(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,countryCode: null == countryCode ? _self.countryCode : countryCode // ignore: cast_nullable_to_non_nullable
as String,currencyCode: null == currencyCode ? _self.currencyCode : currencyCode // ignore: cast_nullable_to_non_nullable
as String,timezone: null == timezone ? _self.timezone : timezone // ignore: cast_nullable_to_non_nullable
as String,inviteCode: null == inviteCode ? _self.inviteCode : inviteCode // ignore: cast_nullable_to_non_nullable
as String,featureFlags: null == featureFlags ? _self._featureFlags : featureFlags // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,rolePermissions: null == rolePermissions ? _self._rolePermissions : rolePermissions // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,branding: null == branding ? _self._branding : branding // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,devMode: null == devMode ? _self.devMode : devMode // ignore: cast_nullable_to_non_nullable
as bool,environment: null == environment ? _self.environment : environment // ignore: cast_nullable_to_non_nullable
as String,pairId: null == pairId ? _self.pairId : pairId // ignore: cast_nullable_to_non_nullable
as String,networkId: null == networkId ? _self.networkId : networkId // ignore: cast_nullable_to_non_nullable
as String,paymentInstructions: null == paymentInstructions ? _self._paymentInstructions : paymentInstructions // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,whatsappGroup: null == whatsappGroup ? _self.whatsappGroup : whatsappGroup // ignore: cast_nullable_to_non_nullable
as String,address: null == address ? _self.address : address // ignore: cast_nullable_to_non_nullable
as String,vatRegime: null == vatRegime ? _self.vatRegime : vatRegime // ignore: cast_nullable_to_non_nullable
as String,vatRegimeConfirmedAt: freezed == vatRegimeConfirmedAt ? _self.vatRegimeConfirmedAt : vatRegimeConfirmedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,wholeDayCountsTwoFrom: freezed == wholeDayCountsTwoFrom ? _self.wholeDayCountsTwoFrom : wholeDayCountsTwoFrom // ignore: cast_nullable_to_non_nullable
as DateTime?,vatId: null == vatId ? _self.vatId : vatId // ignore: cast_nullable_to_non_nullable
as String,legalId: null == legalId ? _self.legalId : legalId // ignore: cast_nullable_to_non_nullable
as String,taxExemptionReason: null == taxExemptionReason ? _self.taxExemptionReason : taxExemptionReason // ignore: cast_nullable_to_non_nullable
as String,street: null == street ? _self.street : street // ignore: cast_nullable_to_non_nullable
as String,city: null == city ? _self.city : city // ignore: cast_nullable_to_non_nullable
as String,postalCode: null == postalCode ? _self.postalCode : postalCode // ignore: cast_nullable_to_non_nullable
as String,vatAccount: null == vatAccount ? _self.vatAccount : vatAccount // ignore: cast_nullable_to_non_nullable
as String,accountingJournals: null == accountingJournals ? _self._accountingJournals : accountingJournals // ignore: cast_nullable_to_non_nullable
as Map<String, Object?>,subscriptionVatRateId: null == subscriptionVatRateId ? _self.subscriptionVatRateId : subscriptionVatRateId // ignore: cast_nullable_to_non_nullable
as String,deskOpacity: null == deskOpacity ? _self.deskOpacity : deskOpacity // ignore: cast_nullable_to_non_nullable
as int,invitationTemplate: null == invitationTemplate ? _self.invitationTemplate : invitationTemplate // ignore: cast_nullable_to_non_nullable
as String,invoiceLegal: null == invoiceLegal ? _self._invoiceLegal : invoiceLegal // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,defaultLocale: null == defaultLocale ? _self.defaultLocale : defaultLocale // ignore: cast_nullable_to_non_nullable
as String,documentLanguageConfirmed: null == documentLanguageConfirmed ? _self.documentLanguageConfirmed : documentLanguageConfirmed // ignore: cast_nullable_to_non_nullable
as bool,paper: freezed == paper ? _self.paper : paper // ignore: cast_nullable_to_non_nullable
as String?,invitationTemplates: null == invitationTemplates ? _self._invitationTemplates : invitationTemplates // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,system: null == system ? _self.system : system // ignore: cast_nullable_to_non_nullable
as SystemColumns,
  ));
}


}

// dart format on
