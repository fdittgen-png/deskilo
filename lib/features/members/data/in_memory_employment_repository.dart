// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The employment kept in memory, with the rules of the server: a change follows the last revision, terms never overlap, new
// terms end the open ones before them, and a request sent again is answered as before.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/employment.dart';
import '../domain/employment_overview.dart';
import '../domain/employment_repository.dart';

/// One business's line of employment for one member.
class _Line {
  final List<EmploymentRevision> terms = [];
  final List<EmployeeAccount?> accounts = [];

  /// The terms as they count: the last revision of each, without those taken back.
  List<EmploymentTerm> get current {
    final last = <String, EmploymentRevision>{for (final entry in terms) entry.term.id: entry};
    return [
      for (final entry in last.values)
        if (!entry.withdrawn) entry.term,
    ]..sort((a, b) => (a.validFrom ?? DateTime(0)).compareTo(b.validFrom ?? DateTime(0)));
  }
}

/// The employment of the businesses of a test or of the demo. [now] stamps a revision, [today] is the business's own day, [currencyOf] its currency,
/// [author] the member who writes, and [ibanProblem] says what is wrong with an IBAN, or null.
class InMemoryEmploymentRepository implements EmploymentRepository {
  InMemoryEmploymentRepository({
    required this.now,
    required this.today,
    required this.currencyOf,
    required this.author,
    required this.ibanProblem,
    this.reach = _everything,
  });

  final DateTime Function() now;
  final DateTime Function() today;
  final String Function(String workspaceId) currencyOf;
  final String author;
  final String? Function(String iban) ibanProblem;

  /// How much the reader of the moment sees of a member's employment.
  final EmploymentReach Function(String memberId) reach;

  /// A reader who sees everything.
  static EmploymentReach _everything(String memberId) => EmploymentReach.whole;

  /// Employs [memberId] as the old switch did: with an unknown start and no amount, written by nobody.
  void carryOver(String workspaceId, String memberId) => _line(workspaceId, memberId).terms.add(
    EmploymentRevision(
      term: EmploymentTerm(
        id: 'term-${++_next}',
        revision: 1,
        validFrom: null,
        validUntil: null,
        pay: const EmploymentPay(),
      ),
      withdrawn: false,
      changedAt: now(),
    ),
  );

  final Map<(String, String), _Line> _lines = {};

  /// request id -> what it asked, what it was answered.
  final Map<String, (String, int)> _requests = {};
  int _next = 0;

  /// The refusal the server gives with [code] and [detail].
  static PostgrestException _refused(String code, String detail) =>
      PostgrestException(message: 'employment: $detail', code: code, details: detail);

  _Line _line(String workspaceId, String memberId) => _lines.putIfAbsent((workspaceId, memberId), _Line.new);

  /// Answers [write] once per request: the same one again gets the first answer, another one under its id is refused.
  int _once(EmploymentChange change, List<Object?> asked, int Function() write) {
    final digest = [change.memberId, change.follows, ...asked].join('|');
    final done = _requests[change.requestId];
    if (done != null) return done.$1 == digest ? done.$2 : throw _refused(DkCode.dkg07, 'request_changed');
    final answer = write();
    _requests[change.requestId] = (digest, answer);
    return answer;
  }

  /// Appends a revision of [term] to [line].
  void _append(_Line line, EmploymentTerm term, {bool withdrawn = false}) => line.terms.add(
    EmploymentRevision(term: term, withdrawn: withdrawn, changedAt: now(), changedBy: author),
  );

  /// [term] as revision [revision], until [until].
  static EmploymentTerm _until(EmploymentTerm term, int revision, DateTime? until) =>
      EmploymentTerm(id: term.id, revision: revision, validFrom: term.validFrom, validUntil: until, pay: term.pay);

  /// Whether two terms hold on one and the same day.
  static bool _overlap(EmploymentTerm a, EmploymentTerm b) => _startsBefore(a, b.validUntil) && _startsBefore(b, a.validUntil);

  static bool _startsBefore(EmploymentTerm term, DateTime? day) =>
      day == null || (term.validFrom?.isBefore(day) ?? true);

  /// [term] with its standing on the business's day.
  EmploymentTerm _judged(EmploymentTerm term) => EmploymentTerm(
    id: term.id,
    revision: term.revision,
    validFrom: term.validFrom,
    validUntil: term.validUntil,
    pay: term.pay,
    standing: (term.validFrom?.isAfter(today()) ?? false)
        ? EmploymentStanding.coming
        : (term.validUntil?.isAfter(today()) ?? true)
        ? EmploymentStanding.inForce
        : EmploymentStanding.past,
  );

  /// What is told of [memberId] with [seen], in the list of all or, with the history, alone.
  Employment _answer(String workspaceId, String memberId, EmploymentReach seen, {required bool alone}) {
    if (seen == EmploymentReach.none) throw _refused(DkCode.dkn01, 'employment_closed');
    final line = _line(workspaceId, memberId);
    final terms = [for (final term in line.current) _judged(term)];
    final account = line.accounts.lastOrNull;
    return Employment(
      memberId: memberId,
      accountGiven: account != null,
      revision: seen.seesTerms ? line.terms.length : null,
      employed: seen.seesTerms ? terms.any((term) => term.standing == EmploymentStanding.inForce) : null,
      terms: seen.seesTerms ? terms : null,
      history: alone && seen.seesTerms ? line.terms.reversed.toList() : null,
      accountRevision: alone && seen == EmploymentReach.whole ? line.accounts.length : null,
      account: alone && seen == EmploymentReach.whole ? account : null,
    );
  }

  @override
  Future<List<Employment>> all(String workspaceId) async => [
    for (final MapEntry(key: (workspace, member), value: line) in _lines.entries.toList())
      if (workspace == workspaceId && (line.terms.isNotEmpty || line.accounts.isNotEmpty))
        _answer(workspaceId, member, reach(member), alone: false),
  ];

  @override
  Future<Employment> of(String workspaceId, String memberId) async => _answer(workspaceId, memberId, reach(memberId), alone: true);

  @override
  Future<int> saveTerm(
    String workspaceId,
    EmploymentChange change, {
    String? termId,
    required DateTime? validFrom,
    DateTime? validUntil,
    EmploymentPay pay = const EmploymentPay(),
  }) async => _once(change, [termId, validFrom, validUntil, pay.monthlyAmountMinor, pay.currencyCode, pay.basis, pay.dueDay, pay.employeeNumber], () {
    final line = _line(workspaceId, change.memberId);
    if (change.follows != line.terms.length) throw _refused(DkCode.dko05, 'employment_changed');
    final before = line.current.where((term) => term.id == termId).firstOrNull;
    if (termId != null && before == null) throw _refused(DkCode.dko01, 'employment_term_unknown');
    if (validFrom == null ? before == null || before.validFrom != null : !(validUntil?.isAfter(validFrom) ?? true)) {
      throw _refused(DkCode.dko01, 'employment_dates');
    }
    final amount = pay.monthlyAmountMinor;
    if (amount != null && amount < 0) throw _refused(DkCode.dko01, 'employment_amount');
    final open = before != null
        ? null
        : line.current.where((term) => term.validUntil == null && _startsBefore(term, validFrom)).firstOrNull;
    final term = EmploymentTerm(
      id: termId ?? 'term-${++_next}',
      revision: line.terms.length + (open == null ? 1 : 2),
      validFrom: validFrom,
      validUntil: validUntil,
      pay: EmploymentPay(
        monthlyAmountMinor: amount,
        currencyCode: amount == null ? null : pay.currencyCode ?? currencyOf(workspaceId),
        basis: pay.basis.trim(),
        dueDay: pay.dueDay,
        employeeNumber: pay.employeeNumber.trim(),
      ),
    );
    if (line.current.any((other) => other.id != term.id && other.id != open?.id && _overlap(other, term))) {
      throw _refused(DkCode.dko01, 'employment_overlap');
    }
    if (open != null) _append(line, _until(open, line.terms.length + 1, validFrom));
    _append(line, term);
    return line.terms.length;
  });

  @override
  Future<int> end(String workspaceId, EmploymentChange change, {required DateTime until}) async =>
      _once(change, [until], () {
        final line = _line(workspaceId, change.memberId);
        if (change.follows != line.terms.length) throw _refused(DkCode.dko05, 'employment_changed');
        final lasting = line.current.where((term) => term.validUntil?.isAfter(until) ?? true).toList();
        if (lasting.isEmpty) throw _refused(DkCode.dko01, 'employment_nothing_to_end');
        for (final term in lasting) {
          final begun = _startsBefore(term, until);
          _append(line, _until(term, line.terms.length + 1, begun ? until : term.validUntil), withdrawn: !begun);
        }
        return line.terms.length;
      });

  @override
  Future<int> saveAccount(
    String workspaceId,
    EmploymentChange change, {
    required String holder,
    required String iban,
    required String bic,
  }) async => _once(change, [holder, iban, bic], () {
    final line = _line(workspaceId, change.memberId);
    if (change.follows != line.accounts.length) throw _refused(DkCode.dko05, 'account_changed');
    final compact = iban.replaceAll(RegExp(r'\s'), '').toUpperCase();
    final problem = compact.isEmpty ? 'iban_empty' : ibanProblem(compact);
    line.accounts.add(
      '$holder$iban$bic'.trim().isEmpty
          ? null
          : EmployeeAccount(
              holder: holder.trim(),
              iban: compact,
              bic: bic.replaceAll(RegExp(r'\s'), '').toUpperCase(),
              valid: problem == null,
              detail: problem ?? '',
            ),
    );
    return line.accounts.length;
  });
}
