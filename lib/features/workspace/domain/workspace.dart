// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/jurisdiction/installed_postal_layouts.dart';

part 'workspace.freezed.dart';

/// What a link into a WhatsApp group looks like. The server judges by the same
/// rule (whatsapp_link_ok); one table of examples is read by the tests of both.
abstract final class WhatsappGroupRules {
  /// Every WhatsApp group invite link starts with this — anything else
  /// is not a group invite and is rejected client- AND server-side.
  static const String linkPrefix = 'https://chat.whatsapp.com/';

  /// Whether [link] is an invitation into a WhatsApp group.
  ///
  /// The address, a code, and after it at most a query of plain name=value
  /// pairs: which names WhatsApp appends is its own choice.
  static bool isInvitation(String link) =>
      _invitation.hasMatch(link) && link.split('?').skip(1).join('?').length <= 200;

  static final _invitation = RegExp(
    '^${RegExp.escape(linkPrefix)}(invite/)?[A-Za-z0-9_-]{4,64}/?'
    r'(\?[A-Za-z0-9._%-]+=[A-Za-z0-9._%-]*(&[A-Za-z0-9._%-]+=[A-Za-z0-9._%-]*)*)?$',
  );

  /// '' (no group) or a real chat.whatsapp.com invite link.
  static bool isValid(String link) => link.isEmpty || isInvitation(link);
}

/// One coworking community (spec §3). Currency defaults from the country;
/// the owner may override it (decided 2026-07-07).
@freezed
sealed class Workspace with _$Workspace implements SystemStamped, SpaceSide {
  const Workspace._();

  /// The declared environment; anything unknown reads as development.
  @override
  WorkspaceEnvironment get env => WorkspaceEnvironment.fromWire(environment);

  const factory Workspace({
    required String id,
    required String name,
    required String countryCode,
    required String currencyCode,
    required String timezone,
    required String inviteCode,

    /// Per-workspace feature overrides (#146): WorkspaceFeature.name →
    /// bool. Absent key = the feature's registry default (ON); resolve
    /// with [resolveEnabledFeatures].
    @Default(<String, dynamic>{}) Map<String, dynamic> featureFlags,

    /// #513 — the role→permission matrix as stored: role wire name →
    /// list of permission wire names. Absent role key = the defaults
    /// (see workspace_permission.dart). Owners are never stored.
    @Default(<String, dynamic>{}) Map<String, dynamic> rolePermissions,

    /// #1289 — the workspace's colours as stored (`workspaces.branding`):
    /// `seed_color` #RRGGBB, `office_palette` [#RRGGBB…], `seat_palette`
    /// key. Empty for a workspace that chose nothing, which is almost all
    /// of them; read through [WorkspaceBranding].
    @Default(<String, dynamic>{}) Map<String, dynamic> branding,

    /// Workspace-wide developer mode (#419, 0081): admin/owner-set,
    /// applies to every member on every device (realtime-pushed).
    /// Distinct from [environment] — this one only opens the e-invoice
    /// TEST endpoints; a production space may legitimately use them
    /// while rehearsing, and a development space is not sending real
    /// documents anywhere at all.
    @Default(false) bool devMode,

    /// #917 — whether this workspace is REAL. `'dev'` (the default, and
    /// what every workspace that predates 0160 became) says it is a
    /// place to try things out: the app says so on every screen and
    /// every document it prints carries the development watermark.
    /// `'prod'` is a deliberate statement by the owner that the
    /// invoices leaving here are owed.
    @Default('dev') String environment,

    /// #987 — the pair this workspace belongs to: its dev and its prod
    /// share it. Empty for a lone workspace.
    @Default('') String pairId,

    /// The workspace's network identity (`workspaces.network_id`): the
    /// birth record `installation id:local id` the server stamped, unique
    /// across installations, never updated. Empty for a row read from a
    /// server that predates the column; the target then falls back to
    /// `installation:workspace`.
    @Default('') String networkId,

    /// Owner-configured payment instructions (#155) as stored — decode
    /// with [PaymentInstructions.fromDb]. Empty = none configured.
    @Default(<String, dynamic>{}) Map<String, dynamic> paymentInstructions,

    /// Owner-set WhatsApp group invite link (#231), shown to members in
    /// the directory (#232); '' = no group configured. Shape-checked
    /// against [WhatsappGroupRules.linkPrefix] (0029 column check).
    @Default('') String whatsappGroup,

    /// Postal address (0060): printed on invoices; owner-edited.
    @Default('') String address,

    /// LEGAL IDENTITY (0069) — what an EN 16931 e-invoice cannot omit.
    /// [vatRegime] is the wire value of `VatRegime` (money domain) and
    /// decides which of the two identifiers is required: category `E`
    /// needs [vatId] (BR-E-02), category `O` needs [legalId] and must NOT
    /// carry a VAT id at all (BR-O-02 / BR-CO-26).
    @Default('not_subject') String vatRegime,

    /// #3703 -- when the owner last confirmed [vatRegime] on its editor (the server's time); null: never confirmed,
    /// so the regime is a value of the row, not a confirmed record of the business.
    DateTime? vatRegimeConfirmedAt,

    /// BT-31, the VAT identification number ('FR12345678901').
    @Default('') String vatId,

    /// BT-30, the company register identifier (SIREN/SIRET, HRB, CIF…).
    @Default('') String legalId,

    /// BT-120, why no VAT is charged, in the owner's own words. Category
    /// `E` requires a reason; a VATEX code is added automatically where
    /// the code lists have one.
    @Default('') String taxExemptionReason,

    /// Structured address parts (BT-35/37/38) beside [address], which
    /// stays the free-text block the PDF letterhead prints.
    @Default('') String street,
    @Default('') String city,
    @Default('') String postalCode,

    /// The account VAT is booked to in the FEC export (0072); '' = the
    /// French default 445710. Only the accounting export reads it — the
    /// app books nothing itself.
    @Default('') String vatAccount,

    /// #3470 — the business's accounting journals as stored (`{role: {code,
    /// label}}`); empty = the country add-on's defaults. Every accounting
    /// export reads them through `accountingJournalsOf`.
    @Default({}) Map<String, Object?> accountingJournals,

    /// The subscription tariff's VAT rate (#542, 0109) — fee bands and
    /// overage tax at this rate; '' = the workspace default rate.
    @Default('') String subscriptionVatRateId,

    /// Desk fill opacity percentage (0040): 100 = solid (default), lower
    /// makes desks translucent so a level's background photo shows through.
    /// Clamped 20..100 by the column check.
    @Default(100) int deskOpacity,

    /// Owner-configured invitation message template (0049) with {tag}
    /// placeholders (see [InvitationTags]); '' = use the app's localized
    /// default message. Max length enforced by the column check.
    @Default('') String invitationTemplate,

    /// Legal invoice mentions (0094) — legal form, trade register,
    /// payment terms, penalty/indemnity/escompte clauses, insurance and
    /// special mentions. Raw jsonb; typed access via InvoiceLegal.
    @Default(<String, dynamic>{}) Map<String, dynamic> invoiceLegal,

    /// The workspace's own language (0096, e.g. 'fr'); '' = unset →
    /// the sender's app language. Invitations default to it, and it is the
    /// business's document language (#3850).
    @Default('') String defaultLocale,

    /// #3850 (0753) -- false while the document language the server gave a
    /// business of a country with several shipped languages waits for an
    /// administrator to confirm it; saving the language confirms it.
    @Default(true) bool documentLanguageConfirmed,

    /// #3852 (0768) -- the paper the business's documents are printed on,
    /// 'A4' or 'Letter'; null follows its country.
    String? paper,

    /// Per-locale CUSTOM invitation templates (0096): language code →
    /// template. Absent key → legacy [invitationTemplate] → built-in.
    @Default(<String, dynamic>{}) Map<String, dynamic> invitationTemplates,
    /// #992 — the server's stamp on this row.
    @Default(SystemColumns.none) SystemColumns system,
  }) = _Workspace;

  /// Desk fill opacity as a 0..1 fraction for the painter; a missing
  /// workspace is drawn at 1 (the default of 100) by the callers.
  double get deskOpacityFraction => deskOpacity / 100;

  /// The group link as a launchable https URI for the directory (#232),
  /// or null when no group is configured.
  Uri? get whatsappGroupUri =>
      whatsappGroup.isEmpty ? null : Uri.tryParse(whatsappGroup);
}

/// #917 — is this workspace real?
///
/// The question has exactly two answers and no default that flatters:
/// a space is a development space until its owner says otherwise. Every
/// surface that can be mistaken for a real one — the app itself, and
/// above all the documents it prints — says which it is.
enum WorkspaceEnvironment {
  development('dev'),
  production('prod');

  const WorkspaceEnvironment(this.wire);

  final String wire;

  static WorkspaceEnvironment fromWire(String? wire) =>
      values.where((e) => e.wire == wire).firstOrNull ?? development;

  /// [wire] as a named side; null where it names neither (an invitation
  /// that does not say says nothing, rather than "development").
  static WorkspaceEnvironment? tryWire(String? wire) =>
      values.where((e) => e.wire == wire).firstOrNull;

  bool get isDevelopment => this == WorkspaceEnvironment.development;

  bool get isProduction => this == WorkspaceEnvironment.production;
}

/// One side of a space as a list shows it: its environment, and the pair
/// its two sides share ('' for a space without a twin).
abstract interface class SpaceSide {
  String get id;
  String get pairId;
  WorkspaceEnvironment get env;
}

extension WorkspaceAddressX on Workspace {
  /// The business's address on one line: its street, post code and town in the
  /// order of its country, else the free text of a business that never gave its
  /// address in parts.
  String get addressOnPaper {
    final line = addressLineOf(street: street, postalCode: postalCode, city: city, country: countryCode);
    return line.isEmpty ? address.trim() : line;
  }
}

/// See the environment getters.
extension WorkspaceEnvironmentX on Workspace {
  /// Shorthand for the many places that only care whether to warn.
  bool get isDevelopment => env.isDevelopment;
}
