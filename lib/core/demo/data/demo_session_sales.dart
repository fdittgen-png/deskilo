// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The three amounts of the Demo's classes and the rows behind them, by the rules of `kpi_session_sales`: what was
// invoiced and received comes from the business's own invoices, payments and credit notes, what the classes were worth
// from the shares a teacher's fee is reckoned from. Every figure and every list reads the same facts.
import 'package:timezone/timezone.dart' as tz;

import '../../text/collation.dart';
import '../../time/workspace_calendar.dart' show workspaceLocationOf;
import '../seed/demo_course_features.dart' show FeeWorthGap;
import '../seed/demo_studio_class_worth.dart';
import '../seed/demo_studio_history_money.dart' show demoStudioHistoryOf, demoStudioInvoiceIdOf;
import '../seed/demo_studio_history_seed.dart';
import 'demo_kpi_domain.dart';
import 'demo_money.dart';
import 'demo_session_kpi.dart';

/// One line of money: a document, a payment, or what one place took of the sale that paid for it.
typedef DemoSaleFact = ({
  /// The figure it counts in.
  String metricId,
  String ref,
  DateTime at,
  SessionSaleKind kind,
  int minor,
  String currency,

  /// The class it is of; null for what is of no single one.
  String? classId,
  String? number,

  /// Whether nobody can work the amount out yet.
  bool open,

  /// The invoice of the sale.
  String sale,

  /// Whether it is the sale's own invoice, and not a credit note.
  bool own,
});

final _passSales = Expando<Map<String, SessionSaleKind>>('demo passes sold');

/// Remembers that the invoice [invoiceId] of [money] sold a pass: one [counted] down, or a membership.
void noteDemoPassSale(DemoMoney money, String invoiceId, {required bool counted}) =>
    (_passSales[money] ??= {})[invoiceId] = counted ? SessionSaleKind.pass : SessionSaleKind.membership;

/// What the sale of [kind] is called among the rows.
SessionSaleKind _kindOf(DemoStudioSaleKind kind) => switch (kind) {
  DemoStudioSaleKind.single => SessionSaleKind.place,
  DemoStudioSaleKind.pass || DemoStudioSaleKind.trial => SessionSaleKind.pass,
  DemoStudioSaleKind.membership => SessionSaleKind.membership,
};

/// Every line of money of the classes of the business whose books are [money]; [classes] are its classes by id. The
/// worth of a class counts once it is over at [now], on the day it was held.
List<DemoSaleFact> demoSaleFactsOf(DemoMoney money, Map<String, DemoCountedClass> classes, {required DateTime now}) {
  final years = demoStudioHistoryOf(money);
  final classOf = {
    if (years != null)
      for (final b in years.bookings)
        if (b.paidBy case final sale? when sale.kind == DemoStudioSaleKind.single) sale: b.held.id,
  };
  final invoiceOf = {
    for (final i in years?.invoices ?? const <DemoStudioInvoice>[]) i.sale: demoStudioInvoiceIdOf(i.number),
  };
  final sold = <String, ({SessionSaleKind kind, String? classId})>{
    for (final MapEntry(key: sale, value: id) in invoiceOf.entries)
      id: (kind: _kindOf(sale.kind), classId: classOf[sale]),
    for (final MapEntry(key: id, value: kind) in (_passSales[money] ?? const {}).entries)
      id: (kind: kind, classId: null),
  };
  return [
    for (final i in money.invoices)
      if (sold[i.creditOfInvoiceId ?? i.id] case final of? when i.voidedAt == null) ...[
        (
          metricId: salesInvoicedKpiId, ref: i.id, at: i.issuedAt, kind: of.kind, minor: i.totalCents,
          currency: i.currency, classId: of.classId, number: i.number, open: false, sale: i.creditOfInvoiceId ?? i.id,
          own: i.creditOfInvoiceId == null,
        ),
        for (final (n, p) in _paymentsOf(money, i.id).indexed)
          (
            metricId: salesReceivedKpiId, ref: '${i.id}/$n', at: p.at, kind: of.kind, minor: p.minor,
            currency: i.currency, classId: of.classId, number: i.number, open: false, sale: i.creditOfInvoiceId ?? i.id,
            own: i.creditOfInvoiceId == null,
          ),
      ],
    if (years != null) ..._worths(years, invoiceOf, classes, now),
  ];
}

/// The money that came in on the invoice [id], or was paid back on a credit note, each with its moment.
Iterable<({DateTime at, int minor})> _paymentsOf(DemoMoney money, String id) sync* {
  final parts = money.invoiceMatchPaymentsStore[id] ?? const [];
  for (final m in parts.isEmpty ? [?money.invoiceMatchesStore[id]] : parts) {
    if (!m.pending && m.paidCents != 0) yield (at: m.matchedAt, minor: m.paidCents);
  }
  for (final r in money.creditNoteRefundsStore[id] ?? const <Never>[]) {
    // what is kept for the next invoice was not paid back
    if (!r.pending && r.way?.name != 'credit') yield (at: r.paidAt, minor: -r.amountCents);
  }
}

/// What the places of the classes over at [now] took of their sales, by the invoices [invoiceOf] names, and a line of
/// nothing for each class whose worth nobody can read.
Iterable<DemoSaleFact> _worths(
  DemoStudioHistory years,
  Map<DemoStudioSale, String> invoiceOf,
  Map<String, DemoCountedClass> classes,
  DateTime now,
) sync* {
  final shared = demoStudioSalesShared(years);
  DemoCountedClass? over(String id) => switch (classes[id]) {
    final c? when !c.endsAt.isAfter(now) => c,
    _ => null,
  };
  DemoSaleFact line(DemoStudioShare s, DemoCountedClass held, int minor, String ref) => (
    metricId: sessionsValueKpiId, ref: ref, at: held.startsAt, kind: _kindOf(s.sale.kind), minor: minor,
    currency: 'GBP', classId: s.classId, number: null, open: false, sale: invoiceOf[s.sale] ?? s.sale.id, own: false,
  );
  for (final (n, s) in shared.shares.indexed) {
    if (over(s.classId) case final held?) yield line(s, held, s.minor, 'share-$n');
  }
  for (final (n, s) in shared.putBack.indexed) {
    if (over(s.classId) case final held?) {
      yield line(s, held, s.minor, 'back-$n-use');
      yield line(s, held, -s.minor, 'back-$n-put-back');
    }
  }
  for (final c in years.classes) {
    if (over(c.id) case final held? when shared.worthOf(c.id).missing.contains(FeeWorthGap.unreadable)) {
      yield (
        metricId: sessionsValueKpiId, ref: 'open-${c.id}', at: held.startsAt, kind: SessionSaleKind.pass, minor: 0,
        currency: 'GBP', classId: c.id, number: null, open: true, sale: 'open-${c.id}', own: false,
      );
    }
  }
}

/// A line of money with what puts it in its place among the rows, and the moment that may be shown of it.
typedef _Sortable = ({DemoSaleFact fact, bool among, DateTime day, DateTime shown});

/// One question on the money of the classes, answered as the server does.
class DemoSalesQuestion {
  /// Asks [query] of [facts] in `[from, to)` at [now]; [classes] are the classes of the business by id.
  DemoSalesQuestion({
    required this.facts,
    required this.classes,
    required this.from,
    required this.to,
    required this.query,
    required this.now,
    required this.timezone,
    this.feeOf,
  });

  final List<DemoSaleFact> facts;
  final Map<String, DemoCountedClass> classes;
  final DateTime from;
  final DateTime to;
  final SessionKpiQuery query;
  final DateTime now;
  final String timezone;

  /// The fee of a class by its id; null for whoever may not read the fees of teachers.
  final SessionClassFee? Function(String classId)? feeOf;

  static const _teacher = SessionKpiDimension.practitioner;

  /// How many rows one page has, as the server sends them.
  static const _pageOf = 100;

  /// The same question on how full the classes were: it says which teachers may be named.
  late final _held = DemoHeldQuestion.of(
    classes.values, from: from, to: to, query: query, now: now, timezone: timezone,
  );

  /// The parts [f] belongs to under [d]: one, or a part for each teacher of its class.
  Set<String> _keysOf(DemoSaleFact f, SessionKpiDimension d) {
    final held = classes[f.classId];
    if (held == null) return const {sessionSalesNotAllocated};
    if (d != _teacher) return {_held.keyOf(held, d)};
    if (held.teachers.isEmpty) return const {SessionKpiQuery.noRoom};
    return {for (final t in held.teachers) if (_held.named.contains(t.id)) t.id else SessionKpiQuery.others};
  }

  /// The lines of the period under a filter other than the teacher's.
  late final _asked = [
    for (final f in facts)
      if (!f.at.isBefore(from) && f.at.isBefore(to))
        if (query.filterBy == null ||
            query.filterBy == _teacher ||
            _keysOf(f, query.filterBy!).contains(query.filterValue))
          f,
  ];

  /// The lines the answer is made of.
  late final _scope = [
    for (final f in _asked)
      if (query.filterBy != _teacher || _keysOf(f, _teacher).contains(query.filterValue)) f,
  ];

  /// Whether the teachers who stand together have too few customers between them, or the one asked for has.
  bool get _withheld {
    final others = [
      for (final f in _asked)
        if (_keysOf(f, _teacher).contains(SessionKpiQuery.others)) classes[f.classId]!,
    ];
    return (others.isNotEmpty && {for (final c in others) ...c.holders}.length < sessionSalesKpis.last.minCohort!) ||
        (query.filterBy == _teacher && _held.withheld);
  }

  /// The three amounts of [lines].
  static SessionSalesAmounts _amountsOf(Iterable<DemoSaleFact> lines) {
    int sum(String id) => lines.fold(0, (n, f) => f.metricId == id ? n + f.minor : n);
    return (invoiced: sum(salesInvoicedKpiId), received: sum(salesReceivedKpiId), value: sum(sessionsValueKpiId));
  }

  /// What the classes over at the end of the period left of each sale of [lines] whose own invoice falls into it; below
  /// nothing where they took more than is left of it.
  List<int> _leftOf(Iterable<DemoSaleFact> lines) {
    final sales = <String, int>{}, own = <String>{}, used = <String, int>{};
    for (final f in lines) {
      if (f.metricId != salesInvoicedKpiId || f.kind == SessionSaleKind.membership) continue;
      sales[f.sale] = (sales[f.sale] ?? 0) + f.minor;
      if (f.own) own.add(f.sale);
    }
    for (final f in facts) {
      if (f.metricId == sessionsValueKpiId && f.at.isBefore(to)) used[f.sale] = (used[f.sale] ?? 0) + f.minor;
    }
    return [for (final s in own) sales[s]! - (used[s] ?? 0)];
  }

  /// The parts of [lines] under the cut, in the order of the server.
  List<SessionSalesPart> _partsOf(List<DemoSaleFact> lines) {
    final cut = query.cut;
    if (cut == null) return const [];
    final placed = <String, List<DemoSaleFact>>{}, names = <String, String>{};
    for (final f in lines) {
      for (final key in _keysOf(f, cut)) {
        (placed[key] ??= []).add(f);
      }
      if (classes[f.classId] case final c?) {
        if (cut == SessionKpiDimension.service) names[c.service.id] = c.service.name;
        if (cut == SessionKpiDimension.room) names[c.room] = c.room;
        if (cut == _teacher) names.addAll({for (final t in c.teachers) t.id: t.name});
      }
    }
    return [
      for (final MapEntry(:key, value: own) in placed.entries)
        (key: key, name: names[key] ?? '', amounts: _amountsOf(own)),
    ]..sort(_order);
  }

  /// What is of no single part last, days and hours in their own order, the rest by name and the nameless behind them.
  static int _order(SessionSalesPart a, SessionSalesPart b) {
    final none = [a, b].map((p) => p.key == sessionSalesNotAllocated).toList();
    if (none[0] != none[1]) return none[0] ? 1 : -1;
    if ((int.tryParse(a.key), int.tryParse(b.key)) case (final x?, final y?)) return x.compareTo(y);
    if (a.name.isEmpty != b.name.isEmpty) return a.name.isEmpty ? 1 : -1;
    final byName = compareNames(a.name, b.name);
    return byName != 0 ? byName : a.key.compareTo(b.key);
  }

  /// The whole answer.
  SessionSalesKpi answer() {
    if ((query.cut == _teacher || query.filterBy == _teacher) && _withheld) {
      return _answer(quality: const {KpiQuality.unavailable}, reasons: const ['group_too_small']);
    }
    final currencies = {for (final f in _scope) f.currency}.toList()..sort();
    var open = _scope.any((f) => f.open);
    final entries = <SessionSalesInCurrency>[];
    for (final currency in currencies) {
      final lines = [for (final f in _scope) if (f.currency == currency) f];
      final left = _leftOf(lines);
      open = open || left.any((n) => n < 0);
      entries.add(SessionSalesInCurrency(
        currency: currency,
        whole: _amountsOf(lines),
        notUsedMinor: left.fold(0, (sum, n) => n < 0 ? sum : sum + n),
        notAllocatedMinor: _amountsOf(lines.where((f) => f.kind == SessionSaleKind.membership)).invoiced,
        parts: _partsOf(lines),
      ));
    }
    if (entries.isEmpty) return _answer(quality: const {KpiQuality.notApplicable}, reasons: const ['nothing_sold']);
    final reasons = [if (open) 'worth_open', if (to.isAfter(now)) 'period_not_over'];
    return _answer(
      currencies: entries,
      overlap: query.cut == _teacher && _scope.any((f) => _keysOf(f, _teacher).length > 1),
      quality: {if (reasons.isNotEmpty) KpiQuality.partial},
      reasons: reasons,
    );
  }

  /// The answer with what every answer carries.
  SessionSalesKpi _answer({
    List<SessionSalesInCurrency> currencies = const [],
    bool overlap = false,
    required Set<KpiQuality> quality,
    required List<String> reasons,
  }) => SessionSalesKpi(
    cut: query.cut, currencies: currencies, partsOverlap: overlap, quality: quality, reasons: reasons, computedAt: now,
  );

  /// The page of the rows behind [metricId], one of the three amounts, that begins at [after]. [people] is whether the
  /// reader may see people: without it no row names its class.
  SessionRowsPage saleRows(String metricId, {required int after, required bool people}) {
    final worth = metricId == sessionsValueKpiId;
    if ((worth || query.filterBy == _teacher) && _withheld) {
      return const SessionRowsPage(rows: [], next: null, withheld: true);
    }
    final rows = [
      for (final f in _scope)
        if (f.metricId == metricId)
          _sortable(f, among: people && _keysOf(f, _teacher).contains(SessionKpiQuery.others)),
    ]..sort(_bySale);
    final end = after + _pageOf;
    return SessionRowsPage(
      withheld: false,
      next: rows.length > end ? end : null,
      rows: [for (final r in rows.skip(after).take(_pageOf)) _saleRow(r, people: people)],
    );
  }

  /// [f] with what puts it in its place among the rows: the day of a worth, else its moment; and whether it is [among]
  /// the teachers with few customers, of whose worths only the day may be said.
  _Sortable _sortable(DemoSaleFact f, {required bool among}) {
    if (f.metricId != sessionsValueKpiId) return (fact: f, among: among, day: f.at, shown: f.at);
    final zone = workspaceLocationOf(timezone);
    final local = tz.TZDateTime.from(f.at, zone);
    final day = tz.TZDateTime(zone, local.year, local.month, local.day).toUtc();
    return (fact: f, among: among, day: day, shown: among ? day : f.at);
  }

  /// The order of the server: by day, what is among others behind the rest, then by what is shown of the moment.
  static int _bySale(_Sortable a, _Sortable b) {
    var by = a.day.compareTo(b.day);
    if (by == 0) by = (a.among ? 1 : 0) - (b.among ? 1 : 0);
    if (by == 0) by = a.shown.compareTo(b.shown);
    return by == 0 ? a.fact.ref.compareTo(b.fact.ref) : by;
  }

  /// [r] as a row; it names its class only to whoever may see [people], and never among the others.
  SessionSaleRow _saleRow(_Sortable r, {required bool people}) => SessionSaleRow(
    at: r.shown,
    service: classes[r.fact.classId]?.service.name ?? '',
    sessionId: people && !r.among ? r.fact.classId : null,
    kind: r.fact.kind,
    amountMinor: r.fact.minor,
    currency: r.fact.currency,
    number: r.fact.number,
    open: r.fact.open,
    dayOnly: r.fact.metricId == sessionsValueKpiId && r.among,
  );

  /// The page of the classes behind the five figures that begins behind the class [after] names; [people] is whether
  /// the reader may see who gave them.
  SessionRowsPage heldRows({required int after, required bool people}) {
    if (_held.withheld) return const SessionRowsPage(rows: [], next: null, withheld: true);
    final all = [..._held.scope]..sort((a, b) {
      final by = a.startsAt.compareTo(b.startsAt);
      return by != 0 ? by : a.id.compareTo(b.id);
    });
    final end = after + _pageOf;
    return SessionRowsPage(
      withheld: false,
      next: all.length > end ? end : null,
      rows: [for (final c in all.skip(after).take(_pageOf)) _heldRow(c, people: people)],
    );
  }

  /// The class [c] as a row.
  SessionHeldRow _heldRow(DemoCountedClass c, {required bool people}) {
    final keys = people ? _held.teacherKeys(c) : const <String>{};
    final paid = people && !keys.contains(SessionKpiQuery.others) && !_withheld;
    return SessionHeldRow(
      at: c.startsAt,
      service: c.service.name,
      sessionId: c.id,
      room: c.room,
      offered: c.offered,
      taken: c.taken,
      came: c.came,
      notCome: c.notCome,
      attendanceOpen: c.attendanceOpen,
      lateCancellations: c.lateNotRefilled,
      waiting: c.waiting,
      teachers: [for (final t in c.teachers) if (keys.contains(t.id)) t],
      teachersWithheld: keys.contains(SessionKpiQuery.others),
      endsAt: c.endsAt,
      fee: paid ? feeOf?.call(c.id) : null,
    );
  }
}

/// Reads the classes and the money of the open business, for the figures and for their rows.
class DemoSessionMoney implements SessionRowsRepository {
  /// [classes] answers every class of the business, [facts] its lines of money, [mayFinances] and [mayPeople] what the
  /// person who looks may see now.
  const DemoSessionMoney({
    required this.classes,
    required this.facts,
    required this.mayFinances,
    required this.mayPeople,
    required this.now,
    required this.timezoneOf,
    this.fees = _none,
  });

  final Future<List<DemoCountedClass>> Function() classes;
  final List<DemoSaleFact> Function(Map<String, DemoCountedClass> classes) facts;
  final Future<bool> Function() mayFinances;
  final Future<bool> Function() mayPeople;

  /// What answers the fee of a class for the person who looks; null when they may not read the fees now.
  final SessionClassFee? Function(String classId)? Function() fees;
  static SessionClassFee? Function(String classId)? _none() => null;
  final DateTime Function() now;
  final String Function(String workspaceId) timezoneOf;

  /// [query] on the classes that start, or the money that moved, in `[from, to)`; refused as the server refuses it.
  Future<DemoSalesQuestion> _ask(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    required SessionKpiQuery query,
    required bool amounts,
  }) async {
    final byTeacher = [query.cut, query.filterBy].contains(SessionKpiDimension.practitioner);
    if ((amounts && !await mayFinances()) || (byTeacher && !await mayPeople())) throw const KpiForbidden();
    final all = {for (final c in await classes()) c.id: c};
    final feeOf = amounts ? null : fees();
    return DemoSalesQuestion(
      // a fee is withheld where the worth of its class would be
      facts: amounts || feeOf != null ? facts(all) : const [],
      feeOf: feeOf,
      classes: all,
      from: from,
      to: to,
      query: query,
      now: now(),
      timezone: timezoneOf(workspaceId),
    );
  }

  /// The three amounts.
  Future<SessionSalesKpi> sales(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    required SessionKpiQuery query,
  }) async => (await _ask(workspaceId, from: from, to: to, query: query, amounts: true)).answer();

  @override
  Future<SessionRowsPage> page(
    String workspaceId,
    String metricId, {
    required DateTime from,
    required DateTime to,
    BiFigureFilter? filter,
    Object? after,
  }) async {
    final amounts = isSessionSalesKpi(metricId);
    final question = await _ask(
      workspaceId,
      from: from,
      to: to,
      query: SessionKpiQuery(filterBy: SessionKpiDimension.values.asNameMap()[filter?.by], filterValue: filter?.value),
      amounts: amounts,
    );
    final people = await mayPeople();
    if (metricId == sessionsValueKpiId && !people) throw const KpiForbidden();
    final start = after as int? ?? 0;
    return amounts
        ? question.saleRows(metricId, after: start, people: people)
        : question.heldRows(after: start, people: people);
  }
}

/// [answer] in the words `kpi_session_sales` sends; null for anything that is not an answer on the amounts.
Map<String, Object?>? demoSessionSalesJson(Object? answer) => switch (answer) {
  final SessionSalesKpi k => {
    'cut': k.cut?.name,
    'currencies': [
      for (final c in k.currencies)
        {
          'currency': c.currency,
          ..._amountsJson(c.whole),
          'not_used_minor': c.notUsedMinor,
          'not_allocated_minor': c.notAllocatedMinor,
          'parts': [for (final p in c.parts) {'key': p.key, 'name': p.name, ..._amountsJson(p.amounts)}],
        },
    ],
    'parts_overlap': k.partsOverlap,
    'quality': [for (final q in k.quality) if (q == KpiQuality.notApplicable) 'not_applicable' else q.name],
    'reasons': k.reasons,
    'computed_at': k.computedAt.toUtc().toIso8601String(),
  },
  _ => null,
};

/// The three amounts as the server sends them.
Map<String, Object?> _amountsJson(SessionSalesAmounts a) =>
    {'invoiced_minor': a.invoiced, 'received_minor': a.received, 'value_minor': a.value};
