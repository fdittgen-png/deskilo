// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4932 -- whether a till is commissioned where it sells: the evidence its country names (the certificate of the app
// release and each till's installation in France; the TSE certification and each till's client registration in
// Germany, with a live TSE), or the owner's exemption with its basis and expiry. And Germany's TSE outages: selling goes
// on until the cutoff, then waits for the TSE or the owner's reasoned reopening. Everything here is the server's
// answer (`counter_readiness_v1`, migration 1183); the owner's three acts go through the port.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// Where a business or a till stands.
enum TillCommissioningState {
  commissioned('commissioned'),

  /// Something is missing, and the owner's exemption runs.
  exempt('exempt'),
  notCommissioned('not_commissioned'),

  /// The country and the declared case name no evidence and need no TSE.
  notRequired('not_required'),

  /// A state this build does not know: nothing is assumed of it.
  unknown('');

  const TillCommissioningState(this.wire);

  final String wire;

  static TillCommissioningState fromWire(String? raw) =>
      values.where((s) => s != unknown && s.wire == raw).firstOrNull ?? unknown;

  /// A till in this state may sell.
  bool get sells =>
      this == commissioned || this == exempt || this == notRequired;
}

/// Whether the business's commissioning only warns or is enforced (`counter.commissioning_mode`).
enum TillCommissioningMode {
  /// A till not commissioned keeps opening and selling, and says so.
  warn('warn'),

  /// A till sells only commissioned; switched on by the owner.
  enforce('enforce'),

  /// A mode this build does not know: read as enforced, nothing is assumed to sell.
  unknown('');

  const TillCommissioningMode(this.wire);

  final String wire;

  static TillCommissioningMode fromWire(String? raw) =>
      values.where((m) => m != unknown && m.wire == raw).firstOrNull ?? unknown;
}

/// Why a piece of commissioning is missing.
enum TillCommissioningReason {
  missing('missing'),
  expired('expired'),
  siteChanged('site_changed'),
  releaseChanged('release_changed'),
  tseReplaced('tse_replaced'),
  tseDisconnected('tse_disconnected'),
  tseTest('tse_test'),
  tseClientMissing('tse_client_missing'),

  /// A reason this build does not know.
  unknown('');

  const TillCommissioningReason(this.wire);

  final String wire;

  static TillCommissioningReason fromWire(String? raw) =>
      values.where((r) => r != unknown && r.wire == raw).firstOrNull ?? unknown;
}

/// A piece of commissioning by name: the evidence a country names, and the TSE's connection and client.
enum TillEvidence {
  releaseCertificate('release_certificate'),
  installation('installation'),
  tseCertification('tse_certification'),
  clientRegistration('client_registration'),
  tseConnection('tse_connection'),
  tseClient('tse_client'),

  /// A piece this build does not know by name.
  unknown('');

  const TillEvidence(this.wire);

  final String wire;

  static TillEvidence fromWire(String? raw) =>
      values.where((e) => e != unknown && e.wire == raw).firstOrNull ?? unknown;
}

/// The reason of a counter refusal (DKL01) that belongs to the commissioning.
enum TillCommissioningRefusal {
  notCommissioned('not_commissioned'),
  outageCutoff('tse_outage_cutoff'),

  /// The owner asked to enforce the commissioning while evidence was missing.
  enforceRefused('enforce_not_commissioned'),

  /// A settings write tried to enforce it past the owner's command.
  enforceByCommand('enforce_by_command'),

  /// Another reason: the counter's own words stand.
  unknown('');

  const TillCommissioningRefusal(this.wire);

  final String wire;

  static TillCommissioningRefusal fromWire(String? raw) =>
      values.where((e) => e != unknown && e.wire == raw).firstOrNull ?? unknown;
}

/// One piece missing: the evidence [kind] (or `tse_connection`, `tse_client`), for the business or a till, and why.
class TillCommissioningGap {
  const TillCommissioningGap({
    required this.kind,
    required this.scope,
    required this.reason,
    this.tillId,
  });

  final String kind;

  /// `business` or `till`.
  final String scope;
  final TillCommissioningReason reason;
  final String? tillId;

  TillEvidence get evidence => TillEvidence.fromWire(kind);
  bool get forTill => scope == 'till';

  factory TillCommissioningGap.fromJson(Object? json) {
    final r = JsonReader.of(
      json,
      context: 'counter_readiness.commissioning.missing',
    );
    return TillCommissioningGap(
      kind: r.stringOr('kind'),
      scope: r.stringOr('scope'),
      reason: TillCommissioningReason.fromWire(r.stringOrNull('reason')),
      tillId: r.stringOrNull('till_id'),
    );
  }
}

/// A kind of evidence the country names: for the business or for each till, and what a record binds.
class TillEvidenceKind {
  const TillEvidenceKind({
    required this.kind,
    required this.scope,
    required this.binds,
  });

  final String kind;

  /// `business` or `till`.
  final String scope;

  /// `none`, `release` (the record names the app release it covers) or `tse` (the TSS connected when it is recorded).
  final String binds;

  bool get forTill => scope == 'till';
  bool get namesRelease => binds == 'release';
  TillEvidence get evidence => TillEvidence.fromWire(kind);

  factory TillEvidenceKind.fromJson(Object? json) {
    final r = JsonReader.of(
      json,
      context: 'counter_readiness.commissioning.kinds',
    );
    return TillEvidenceKind(
      kind: r.stringOr('kind'),
      scope: r.stringOr('scope'),
      binds: r.stringOr('binds', 'none'),
    );
  }
}

/// The commissioning of the business, or of one till.
class TillCommissioning {
  const TillCommissioning({
    required this.state,
    this.exemptUntil,
    this.exemptionBasis = '',
    this.exemptionLapsedAt,
    this.missing = const [],
    this.kinds = const [],
  });

  /// What a server before 1183 answers: no commissioning to show.
  static const none = TillCommissioning(
    state: TillCommissioningState.notRequired,
  );

  final TillCommissioningState state;
  final DateTime? exemptUntil;
  final String exemptionBasis;

  /// When the latest exemption ran out, while none runs.
  final DateTime? exemptionLapsedAt;
  final List<TillCommissioningGap> missing;
  final List<TillEvidenceKind> kinds;

  factory TillCommissioning.fromJson(Object? json) {
    if (json is! Map) return none;
    final r = JsonReader.of(json, context: 'counter_readiness.commissioning');
    return TillCommissioning(
      state: TillCommissioningState.fromWire(r.stringOrNull('state')),
      exemptUntil: r.dateTimeOrNull('exempt_until'),
      exemptionBasis: r.stringOr('exemption_basis'),
      exemptionLapsedAt: r.dateTimeOrNull('exemption_lapsed_at'),
      missing: [
        for (final m in r.listOrAbsent('missing'))
          TillCommissioningGap.fromJson(m),
      ],
      kinds: [
        for (final k in r.listOrAbsent('kinds')) TillEvidenceKind.fromJson(k),
      ],
    );
  }
}

/// A till of the business with what it still misses of its own.
class TillCommissioningTill {
  const TillCommissioningTill({
    required this.tillId,
    required this.name,
    required this.state,
    this.missing = const [],
  });

  final String tillId;
  final String name;
  final TillCommissioningState state;
  final List<TillCommissioningGap> missing;

  factory TillCommissioningTill.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_readiness.tills');
    return TillCommissioningTill(
      tillId: r.stringOr('till_id'),
      name: r.stringOr('name'),
      state: TillCommissioningState.fromWire(r.stringOrNull('state')),
      missing: [
        for (final m in r.listOrAbsent('missing'))
          TillCommissioningGap.fromJson(m),
      ],
    );
  }
}

/// An open TSE outage of a till.
class TillOutage {
  const TillOutage({
    required this.outageId,
    required this.tillId,
    required this.startedAt,
    required this.cutoffAt,
    required this.blocked,
    this.reopenedUntil,
  });

  final String outageId;
  final String tillId;
  final DateTime startedAt;

  /// When new sales stop unless the TSE answers or the owner reopens.
  final DateTime cutoffAt;

  /// Until when the owner's latest decision lets the till sell on.
  final DateTime? reopenedUntil;

  /// New sales are refused now.
  final bool blocked;

  factory TillOutage.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_readiness.outages');
    return TillOutage(
      outageId: r.string('outage_id'),
      tillId: r.stringOr('till_id'),
      startedAt: r.dateTime('started_at'),
      cutoffAt: r.dateTime('cutoff_at'),
      reopenedUntil: r.dateTimeOrNull('reopened_until'),
      blocked: r.boolOr('blocked', fallback: false),
    );
  }
}

/// The owner's acts on the commissioning.
abstract interface class TillCommissioningPort {
  /// Records a piece of evidence of the business ([tillId] null) or of a till; [release] for evidence of a release.
  Future<void> recordEvidence(
    String workspaceId, {
    required String kind,
    required String reference,
    String? tillId,
    String? release,
    DateTime? validUntil,
  });

  /// Exempts the business's tills until [expiresAt], on [basis].
  Future<void> grantExemption(
    String workspaceId, {
    required String basis,
    required DateTime expiresAt,
  });

  /// Switches the commissioning mode; enforcing needs the business and its tills commissioned for [release].
  Future<void> setMode(
    String workspaceId, {
    required TillCommissioningMode mode,
    String? release,
  });

  /// Reopens selling past the cutoff of [outageId] for one more period, for [reason].
  Future<void> reopenOutage(
    String workspaceId, {
    required String outageId,
    required String reason,
  });
}

/// The fields of the owner's commissioning forms.
enum TillCommissioningField {
  kind,
  till,
  reference,
  release,
  basis,
  expiry,
  reason,
}

/// What stops a piece of evidence of [kind] from being recorded; empty when nothing does.
Set<TillCommissioningField> tillEvidenceProblems({
  required TillEvidenceKind? kind,
  required String? tillId,
  required String reference,
  required String release,
}) => {
  if (kind == null) TillCommissioningField.kind,
  if (kind != null && kind.forTill && (tillId ?? '').isEmpty)
    TillCommissioningField.till,
  if (reference.trim().isEmpty) TillCommissioningField.reference,
  if (kind != null && kind.namesRelease && release.trim().isEmpty)
    TillCommissioningField.release,
};

/// What stops an exemption: a basis, and an expiry after [today].
Set<TillCommissioningField> tillExemptionProblems({
  required String basis,
  required DateTime? expiresOn,
  required DateTime today,
}) => {
  if (basis.trim().isEmpty) TillCommissioningField.basis,
  if (expiresOn == null || !expiresOn.isAfter(today))
    TillCommissioningField.expiry,
};
