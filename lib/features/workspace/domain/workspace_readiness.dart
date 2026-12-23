// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1636 — how far a space is from being usable, one section at a time,
// as workspace_readiness (0285) reads it from what the space holds.
// Nothing here is a checkbox: a section is ready because the data is
// there, and recovery stays unverified until evidence exists — a real
// export the app recorded within the recent-export window (0301;
// `readiness.recent_export_days`, 90 days by default, 0457). Setting an optional
// section aside for later (0307) is the one explicit choice stored, and it
// only moves the next step on: it never makes a section ready.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/instance/schema_compatibility.dart';

enum ReadinessArea {
  /// Whether the server runs the schema this build needs — asked by the
  /// app itself (#1312), not by workspace_readiness.
  backend,
  regionRules,
  resources,
  pricing,
  invitations,
  payments,

  /// 0295 — a validation policy nobody present can satisfy.
  rolesValidation,
  recovery,

  /// 0287 — what the switched-on features still need locally (0280).
  localSetup,

  /// 0295 — assistant (MCP) access: optional, listed only while
  /// `mcpAccess` is on, never required for a booking.
  assistant,

  /// 0296 — the space has been used: one booking that stands.
  firstBooking,

  /// 0399 (#2332) — what plain members may do: required until they hold
  /// makeReservations (a new space grants them nothing).
  memberPermissions,

  /// 0399 (#2332) — the seller's legal identity and address, required
  /// while invoicing is effective: no invoice is issued without it.
  legalIdentity,
  unknown,
}

enum ReadinessState {
  ready,
  needsConfiguration,

  /// Someone outside the space has to act: the installation's operator.
  needsOperator,

  /// Nothing to set up here: no policy asks for a validator, say.
  notApplicable,
  unverified,

  /// The answer could not be read.
  unavailable,
}

/// Who can move a section forward: the space's owner, the installation's
/// operator, or a database administrator (assistant eligibility).
enum ReadinessActor { owner, operator, administrator }

class ReadinessSection {
  const ReadinessSection({
    required this.area,
    required this.state,
    required this.required,
    required this.route,
    this.actor = ReadinessActor.owner,
    this.reason,
    this.recordedAt,
    this.acknowledged = false,
  });

  final ReadinessArea area;
  final ReadinessState state;

  /// Blocks a first real booking when true; later operations otherwise.
  final bool required;

  /// Where it is set up.
  final String route;

  final ReadinessActor actor;

  /// The server's code for why, where the state alone does not say it
  /// (`too_few_validators`, `no_policies`, `no_evidence`,
  /// `recent_export`, `stale_export`, `not_exposed`, `eligibility_*`);
  /// null otherwise.
  final String? reason;

  /// 0301 — when the evidence behind the recovery section was recorded:
  /// the last completed export. Null when there is none.
  final DateTime? recordedAt;

  /// 0307 — the caller set this optional section aside for later, and it
  /// is still what it was then. The state is unchanged by it.
  final bool acknowledged;

  /// 0307 — whether this section may be set aside for later: optional,
  /// and something is still open. The backend check is the app's own.
  bool get canSetAside =>
      !required &&
      area != ReadinessArea.backend &&
      area != ReadinessArea.unknown &&
      state != ReadinessState.ready &&
      state != ReadinessState.notApplicable &&
      state != ReadinessState.unavailable;

  /// Only what someone must still do blocks. An unverified or unavailable
  /// answer is shown, never demanded: offline is not a missing setup.
  bool get blocking =>
      required &&
      (state == ReadinessState.needsConfiguration ||
          state == ReadinessState.needsOperator);

  /// Counts towards "n of m ready"; a not-applicable section does not.
  bool get applicable => state != ReadinessState.notApplicable;

  static List<ReadinessSection> listFromJson(Object? json) => [
    for (final s in json is List ? json : const [])
      if (s is Map)
        ReadinessSection(
          area: readinessAreaOf(s['section']),
          state: switch (s['state']) {
            'ready' => ReadinessState.ready,
            'needs_configuration' => ReadinessState.needsConfiguration,
            'needs_operator' => ReadinessState.needsOperator,
            'not_applicable' => ReadinessState.notApplicable,
            'unavailable' => ReadinessState.unavailable,
            _ => ReadinessState.unverified,
          },
          actor: switch (s['actor']) {
            'operator' => ReadinessActor.operator,
            'administrator' => ReadinessActor.administrator,
            _ => ReadinessActor.owner,
          },
          reason: s['reason'] is String ? s['reason'] as String : null,
          recordedAt: s['recorded_at'] is String
              ? DateTime.tryParse(s['recorded_at'] as String)
              : null,
          required: s['required'] == true,
          acknowledged: s['acknowledged'] == true,
          route: s['route'] is String && '${s['route']}'.startsWith('/')
              ? s['route'] as String
              : '/workspace-settings',
        ),
  ];
}

/// The area the server's section code names; unknown for a code this
/// build does not know (#2332 reads it back from an attention line).
ReadinessArea readinessAreaOf(Object? code) => switch (code) {
  'region_rules' => ReadinessArea.regionRules,
  'resources' => ReadinessArea.resources,
  'pricing' => ReadinessArea.pricing,
  'invitations' => ReadinessArea.invitations,
  'payments' => ReadinessArea.payments,
  'roles_validation' => ReadinessArea.rolesValidation,
  'recovery' => ReadinessArea.recovery,
  'local_setup' => ReadinessArea.localSetup,
  'assistant' => ReadinessArea.assistant,
  'first_booking' => ReadinessArea.firstBooking,
  'member_permissions' => ReadinessArea.memberPermissions,
  'legal_identity' => ReadinessArea.legalIdentity,
  _ => ReadinessArea.unknown,
};

/// 0307 — the server's name for [area]; null for the app's own backend
/// check and for a section this build does not know.
String? readinessSectionCode(ReadinessArea area) => switch (area) {
  ReadinessArea.regionRules => 'region_rules',
  ReadinessArea.resources => 'resources',
  ReadinessArea.pricing => 'pricing',
  ReadinessArea.invitations => 'invitations',
  ReadinessArea.payments => 'payments',
  ReadinessArea.rolesValidation => 'roles_validation',
  ReadinessArea.recovery => 'recovery',
  ReadinessArea.localSetup => 'local_setup',
  ReadinessArea.assistant => 'assistant',
  ReadinessArea.firstBooking => 'first_booking',
  ReadinessArea.memberPermissions => 'member_permissions',
  ReadinessArea.legalIdentity => 'legal_identity',
  ReadinessArea.backend || ReadinessArea.unknown => null,
};

/// #1636 — the backend section, from the app's own schema check: the
/// server behind this build needs its operator (and blocks, since the
/// first screen reading a missing column fails); an unanswered question
/// stays unverified and never blocks.
ReadinessSection backendReadiness(SchemaCompatibility? compatibility) =>
    ReadinessSection(
      area: ReadinessArea.backend,
      state: switch (compatibility) {
        SchemaCompatibility.current ||
        SchemaCompatibility.ahead => ReadinessState.ready,
        SchemaCompatibility.behind => ReadinessState.needsOperator,
        SchemaCompatibility.unknown || null => ReadinessState.unverified,
      },
      required: true,
      route: '/server',
      actor: ReadinessActor.operator,
    );

/// The first section that still needs something, blockers before the
/// rest, in the server's order; null when nothing is left to set up.
/// An unverified section is never "next": it is shown, not demanded; nor
/// is one the caller set aside for later (0307).
ReadinessSection? nextReadinessStep(List<ReadinessSection> sections) {
  final known = [
    for (final s in sections)
      if (s.area != ReadinessArea.unknown && !s.acknowledged) s,
  ];
  for (final s in known) {
    if (s.blocking) return s;
  }
  for (final s in known) {
    if (s.state == ReadinessState.needsConfiguration ||
        s.state == ReadinessState.needsOperator) {
      return s;
    }
  }
  return null;
}

/// #4418 -- why a readiness step is in its state, as the server names it,
/// decoded once for its words. Another `eligibility_` reason is
/// [eligibilityOther]; any other reason has no words of its own ([unknown]).
enum ReadinessReason {
  tooFewValidators('too_few_validators'),
  membersCannotBook('members_cannot_book'),
  invoicingNeedsIdentity('invoicing_needs_identity'),
  sellerRegion('seller_region'),

  /// #5113 (1212) -- a site in another country with another currency: a house, not a site.
  siteNeedsHouse('site_needs_house'),
  noPolicies('no_policies'),
  noEvidence('no_evidence'),
  recentExport('recent_export'),
  staleExport('stale_export'),
  notExposed('not_exposed'),
  eligibilityRequested('eligibility_requested'),
  eligibilityExpired('eligibility_expired'),
  eligibilityNoIdentity('eligibility_no_identity'),

  /// An eligibility reason this app does not name one by one.
  eligibilityOther('eligibility_'),

  /// No reason, or one this app does not word.
  unknown('');

  const ReadinessReason(this.wire);

  /// The reason as the server sends it ([eligibilityOther]: its prefix).
  final String wire;

  /// [raw] as this app reads it.
  static ReadinessReason fromWire(String? raw) {
    for (final r in values) {
      if (r != unknown && r != eligibilityOther && r.wire == raw) return r;
    }
    if (raw != null && raw.startsWith(eligibilityOther.wire)) return eligibilityOther;
    return unknown;
  }
}

/// One invoice or credit note issued from a site that needs a business of its own ([ReadinessReason.siteNeedsHouse]),
/// as the invoice froze its seller.
class ForeignSiteInvoice {
  const ForeignSiteInvoice({
    required this.id,
    required this.number,
    required this.day,
    required this.site,
    required this.country,
    required this.amountCents,
    required this.currency,
    this.voided = false,
  });

  final String id;
  final String number;

  /// The day of issue where the business is, as `2025-02-01`.
  final String day;

  /// The site's name on the day of issue; it stays when the site is removed.
  final String site;

  /// The ISO 3166 country the invoice was issued from.
  final String country;
  final int amountCents;
  final String currency;
  final bool voided;

  /// One row of the server's list.
  factory ForeignSiteInvoice.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'invoices_from_foreign_sites_v1');
    return ForeignSiteInvoice(
      id: r.string('id'),
      number: r.stringOr('number'),
      day: r.string('day'),
      site: r.stringOr('site'),
      country: r.string('country'),
      amountCents: r.integer('amount_cents'),
      currency: r.string('currency'),
      voided: r.isTrue('voided'),
    );
  }
}

/// The invoices issued from such sites that were read so far, newest first.
class ForeignSiteInvoicePage {
  const ForeignSiteInvoicePage({this.total = 0, this.rows = const [], this.next});

  /// How many there are, those not read yet included.
  final int total;
  final List<ForeignSiteInvoice> rows;

  /// The invoice the next page continues after; null when there is no more.
  final String? next;

  /// The answer of `invoices_from_foreign_sites_v1`.
  factory ForeignSiteInvoicePage.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'invoices_from_foreign_sites_v1');
    return ForeignSiteInvoicePage(
      total: r.integer('total'),
      rows: [for (final row in r.requiredList('rows')) ForeignSiteInvoice.fromJson(row)],
      next: r.stringOrNull('next'),
    );
  }

  /// This page with [later], the one that follows it.
  ForeignSiteInvoicePage followedBy(ForeignSiteInvoicePage later) =>
      ForeignSiteInvoicePage(total: later.total, rows: [...rows, ...later.rows], next: later.next);
}
