// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which sessions a statement kept in memory is about, and what each earns, as the server finds them: the sessions of its
// month, and those of a month already confirmed that were settled since.
import '../domain/practitioner_engagements.dart';
import '../domain/session_engagement_choice.dart' show engagementsInForce;
import '../domain/session_fee_on_confirm.dart';
import '../domain/session_fee_rules.dart';
import '../domain/session_fee_statements.dart';
import '../domain/session_fee_worth.dart';
import 'in_memory_fee_books.dart';

/// A statement as the memory keeps it.
class KeptFeeStatement {
  KeptFeeStatement({required this.id, required this.supplierId, required this.periodStart});

  final String id;
  final String supplierId;
  final DateTime periodStart;
  bool confirmed = false;
  DateTime? confirmedAt;
  int revision = 1;
  final List<SessionFeeLine> lines = [];

  /// The rule each session line was made with, by line id.
  final Map<String, String> ruleOf = {};
  String? documentId;
  bool generated = false;
  String? invoiceId;
  int? acceptedDifferenceMinor;

  /// The first day of the next month.
  DateTime get periodEnd => DateTime(periodStart.year, periodStart.month + 1);

  /// The sum of its lines.
  int get totalMinor => lines.fold(0, (sum, l) => sum + l.feeMinor);

  /// Whether [day] lies in its month.
  bool holds(DateTime day) => !day.isBefore(periodStart) && day.isBefore(periodEnd);
}

/// The rules and the statements of one business, for as long as it is kept: a port made again goes on with them.
class SessionFeeStore {
  SessionFeeStore([List<SessionFeeRule> rules = const []]) : rules = [...rules];

  final List<SessionFeeRule> rules;
  final List<KeptFeeStatement> statements = [];

  /// The choice saved for a supplier: whether its confirmed statements write a bill.
  final Map<String, FeeOnConfirm> onConfirm = {};

  /// What each request was answered, so that one sent again does nothing twice.
  final Map<String, Object> answered = {};

  /// Counts what is made here, for its ids.
  int next = 0;

  /// Starts with the statement of [supplierId] for [month] confirmed on [confirmedAt], owed by the bill [documentId] the
  /// business made: its lines are what the sessions and the rules of [books] say.
  void keepConfirmed(
    FeeBooks books, {
    required String supplierId,
    required DateTime month,
    required DateTime confirmedAt,
    required String documentId,
  }) {
    final kept = KeptFeeStatement(id: 'fee-statement-${next++}', supplierId: supplierId, periodStart: month);
    statements.add(kept);
    refreshFeeLines(books, rules, kept, statements);
    kept
      ..confirmed = true
      ..confirmedAt = confirmedAt
      ..documentId = documentId
      ..generated = true;
  }
}

typedef _Found = ({GivenSession session, SessionFeeRule? rule, FeeSettleReason? settle, FeeWorth? worth});

/// The sessions [s] is about, by their start: a line, or what is missing.
List<_Found> _sessionsOf(
  FeeBooks books,
  List<SessionFeeRule> rules,
  KeptFeeStatement s,
  List<KeptFeeStatement> all,
) {
  final earlier = [
    for (final x in all)
      if (x.confirmed && x.supplierId == s.supplierId && x.periodStart.isBefore(s.periodStart)) x,
  ];
  final engagements = books.engagements();
  final found = <_Found>[];
  for (final g in books.sessions()) {
    final own = s.holds(g.day);
    if (!own && !earlier.any((x) => x.holds(g.day))) continue;
    if (_paid(g, s, all, ownPeriod: own)) continue;
    final under = engagements.where((e) => e.id == g.engagementId).firstOrNull;
    if (_foundUnder(books, rules, s.supplierId, g, under) case final one?) found.add(one);
  }
  return found..sort((a, b) => a.session.startsAt.compareTo(b.session.startsAt));
}

/// Whether [g] is on another statement already: a confirmed one, or any when it is not of the period of [s].
bool _paid(GivenSession g, KeptFeeStatement s, List<KeptFeeStatement> all, {required bool ownPeriod}) => all.any(
  (x) =>
      (x.id == s.id ? s.confirmed : x.confirmed || !ownPeriod) &&
      x.lines.any(
        (l) => l.kind == FeeLineKind.session && l.sessionId == g.id && l.practitionerId == g.practitionerId,
      ),
);

/// What [g], given under the engagement [under], is for [supplierId]; null when it is none of its sessions.
_Found? _foundUnder(
  FeeBooks books,
  List<SessionFeeRule> rules,
  String supplierId,
  GivenSession g,
  PractitionerEngagement? under,
) {
  final off = g.state == GivenSessionState.calledOff;
  if (under == null || !under.kind.stated) {
    return off || !books.teachersOf(supplierId).contains(g.practitionerId)
        ? null
        : (session: g, rule: null, settle: FeeSettleReason.noEngagement, worth: null);
  }
  if (!under.kind.namesSupplier || under.supplierId != supplierId) return null;
  if (off) return (session: g, rule: null, settle: null, worth: null);
  final rule = _ruleFor(rules, under.id, g);
  // the worth is read for a class that is closed and paid by share alone
  final worth = g.state == GivenSessionState.completed && rule?.basis == FeeBasis.share ? books.worthOf(g.id) : null;
  return (
    session: g,
    rule: rule,
    worth: worth,
    settle: g.state == GivenSessionState.notClosed
        ? FeeSettleReason.notClosed
        : rule == null
        ? FeeSettleReason.noRule
        : worth != null && worth.missing.any((m) => m.waits)
        ? FeeSettleReason.worthOpen
        : null,
  );
}

/// What [found] earns once nothing is missing: an hour's rate is rounded once, half a unit up.
int _earnedBy(_Found found) => switch (found.rule) {
  null => 0,
  SessionFeeRule(basis: FeeBasis.share, :final sharePoints) => feeShareOf(found.worth!.minor, sharePoints!),
  SessionFeeRule(basis: FeeBasis.hour, :final amountMinor) => (amountMinor * found.session.minutes + 30) ~/ 60,
  SessionFeeRule(:final amountMinor) => amountMinor,
};

/// What the teachers of the session [sessionId] earn for it together: for each what a confirmed statement of [all] says,
/// with its confirmed corrections, else what is reckoned now. Null when nobody has an agreed fee, and as long as the fee of
/// one of them is not known.
({int minor, String currency})? feeOfClass(
  FeeBooks books,
  List<SessionFeeRule> rules,
  List<KeptFeeStatement> all,
  String sessionId,
) {
  final confirmed = [for (final s in all) if (s.confirmed) ...s.lines];
  final engagements = books.engagements();
  int? sum;
  for (final g in books.sessions().where((g) => g.id == sessionId)) {
    final line = confirmed
        .where((l) => l.kind == FeeLineKind.session && l.sessionId == g.id && l.practitionerId == g.practitionerId)
        .firstOrNull;
    if (line != null) {
      sum = (sum ?? 0) + line.feeMinor;
      for (final l in confirmed) {
        if (l.correctsLineId == line.id) sum = sum! + l.feeMinor;
      }
      continue;
    }
    final under = engagements.where((e) => e.id == g.engagementId).firstOrNull;
    final found = [
      for (final e in engagements)
        if ((e.practitionerId, e.supplierId) case (final teacher, final supplier?) when teacher == g.practitionerId)
          ?_foundUnder(books, rules, supplier, g, under),
    ].firstOrNull;
    if (found == null) continue;
    if (found.settle != null) return null;
    sum = (sum ?? 0) + _earnedBy(found);
  }
  return sum == null ? null : (minor: sum, currency: books.currency);
}

/// The rule in force under [engagementId] on the day of [g]: the one for its service goes before the one for every service.
SessionFeeRule? _ruleFor(List<SessionFeeRule> rules, String engagementId, GivenSession g) => ([
  for (final r in rules)
    if (r.engagementId == engagementId &&
        (r.serviceId == null || r.serviceId == g.serviceId) &&
        !g.day.isBefore(r.validFrom) &&
        !r.endedBy(g.day))
      r,
]..sort((a, b) => (a.serviceId == null ? 1 : 0).compareTo(b.serviceId == null ? 1 : 0))).firstOrNull;

/// The sessions still to settle of [s], each with the engagements it may take when one is missing.
List<FeeSessionToSettle> feeSessionsToSettle(
  FeeBooks books,
  List<SessionFeeRule> rules,
  KeptFeeStatement s,
  List<KeptFeeStatement> all,
) => [
  for (final (session: g, rule: _, :settle, :worth) in _sessionsOf(books, rules, s, all))
    if (settle != null)
      FeeSessionToSettle(
        sessionId: g.id,
        revision: g.revision,
        practitionerId: g.practitionerId,
        practitionerName: books.practitionerNames[g.practitionerId] ?? '',
        serviceId: g.serviceId,
        serviceName: books.serviceNames[g.serviceId] ?? '',
        engagementId: g.engagementId,
        day: g.day,
        startsAt: g.startsAt,
        minutes: g.minutes,
        reason: settle,
        worthMissing: settle == FeeSettleReason.worthOpen ? worth!.missing : const [],
        choices: settle != FeeSettleReason.noEngagement
            ? const []
            : [
                for (final e in engagementsInForce(
                  [for (final e in books.engagements()) if (e.practitionerId == g.practitionerId) e],
                  serviceId: g.serviceId,
                  day: g.day,
                ))
                  if (e.kind != EngagementKind.unstated) (id: e.id, kind: e.kind),
              ],
      ),
];

/// Brings the session lines of the proposed statement [s] to what the sessions and the rules say now, and answers whether
/// that changed anything; with [dryRun] it only answers.
bool refreshFeeLines(
  FeeBooks books,
  List<SessionFeeRule> rules,
  KeptFeeStatement s,
  List<KeptFeeStatement> all, {
  bool dryRun = false,
}) {
  final fresh = <SessionFeeLine>[];
  final ruleOf = <String, String>{};
  for (final found in _sessionsOf(books, rules, s, all)) {
    final (session: g, :rule, :settle, :worth) = found;
    if (settle != null) continue;
    final id = 'fee-line-${g.id}-${g.practitionerId}';
    if (rule != null) ruleOf[id] = rule.id;
    fresh.add(
      SessionFeeLine(
        id: id,
        kind: FeeLineKind.session,
        sessionId: g.id,
        practitionerId: g.practitionerId,
        practitionerName: books.practitionerNames[g.practitionerId],
        serviceId: g.serviceId,
        serviceName: books.serviceNames[g.serviceId],
        day: g.day,
        startsAt: g.startsAt,
        minutes: g.minutes,
        calledOff: g.state == GivenSessionState.calledOff,
        booked: g.booked,
        attended: g.attended,
        noShows: g.noShows,
        lateCancelled: g.lateCancelled,
        basis: rule?.basis,
        rateMinor: rule?.amountMinor,
        sharePoints: rule?.sharePoints,
        worthMinor: worth?.minor,
        worthMissing: worth?.missing ?? const [],
        feeMinor: _earnedBy(found),
      ),
    );
  }
  final held = [for (final l in s.lines) if (l.kind == FeeLineKind.session) l];
  if (held.length == fresh.length && _signed(held, s.ruleOf) == _signed(fresh, ruleOf)) return false;
  if (dryRun) return true;
  final byHand = [for (final l in s.lines) if (l.kind != FeeLineKind.session) l];
  s.lines
    ..clear()
    ..addAll(fresh)
    ..addAll(byHand);
  s.ruleOf
    ..clear()
    ..addAll(ruleOf);
  s.revision++;
  return true;
}

/// What [lines] say, as one text to compare.
String _signed(List<SessionFeeLine> lines, Map<String, String> ruleOf) => [
  for (final l in lines)
    [
      l.id, l.serviceId, l.startsAt, l.minutes, l.calledOff, l.booked, l.attended, l.noShows, l.lateCancelled,
      ruleOf[l.id], l.basis?.wire, l.rateMinor, l.feeMinor,
      l.sharePoints, l.worthMinor, l.worthMissing.map((m) => m.wire).join(','), //
    ].join('|'),
].join(';');
