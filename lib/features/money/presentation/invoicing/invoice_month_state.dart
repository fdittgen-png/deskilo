// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-e -- what the Invoice-the-month screen holds while it works: who is
// ticked, what is known of each customer, which line is issuing, whether
// something is running and how it ended. One object the screen listens to, so
// the screen itself keeps no scattered state.
import 'package:flutter/foundation.dart';

import '../../application/issue_month.dart';
import '../../application/issue_month_readiness.dart';
import '../../domain/invoice_missing.dart';

class MonthFlowState extends ChangeNotifier {
  MonthFlowState(Iterable<String> memberIds) : _wanted = {...memberIds};

  /// Who the person wants in the run: everyone at first, then their own ticks.
  /// A read never changes it; it only decides who of them can go (#4948).
  final Set<String> _wanted;
  final Map<String, MonthLineProgress> _progress = {};
  MonthReadiness _readiness = const MonthReadiness({});
  MonthIssueReport? _report;
  bool _busy = false;

  /// #4948 -- the read each customer waits for; an answer of an older read is dropped.
  final Map<String, int> _asked = {};
  int _reads = 0;

  /// #4948 -- whether [memberId] is in the run: wanted, and verified by its own check.
  bool isSelected(String memberId) => _wanted.contains(memberId) && isEligible(memberId);

  /// Everybody who is in the run now.
  @visibleForTesting
  Set<String> get selected => {for (final id in _wanted) if (isEligible(id)) id};
  MonthLineProgress? progressOf(String memberId) => _progress[memberId];
  MonthReadiness get readiness => _readiness;
  MonthIssueReport? get report => _report;
  bool get busy => _busy;

  /// #4948 -- verified: its check answered and names nothing of the customer's own (a gap of the business
  /// stops every row at once, at the action), and it has a name. Pending, unknown or blocked never are.
  bool isEligible(String memberId) =>
      switch (_readiness.lines[memberId]) { ReadinessReady() || ReadinessMissing() => true, _ => false } &&
      !needsFix(memberId);

  /// #4948 -- its check has not answered yet.
  bool isChecking(String memberId) => !_readiness.lines.containsKey(memberId) && !needsFix(memberId);

  /// #4948 -- its check failed: not known, so not in the run until checked again.
  bool isUnchecked(String memberId) => _readiness.lines[memberId] is ReadinessUnknown && !needsFix(memberId);

  /// #4948 -- how many wanted customers this run would leave out for want of a check.
  int get uncheckedCount => [for (final id in _wanted) if (isChecking(id) || isUnchecked(id)) id].length;

  /// [memberIds] are about to be read again: what was known of them is set
  /// aside, so a stale answer of one never colours the answer of another.
  /// Returns the read's number, which [readinessArrived] must name.
  int readingAgain(Iterable<String> memberIds) {
    final read = ++_reads;
    final again = memberIds.toSet();
    for (final id in again) {
      _asked[id] = read;
    }
    _readiness = MonthReadiness({
      for (final e in _readiness.lines.entries)
        if (!again.contains(e.key)) e.key: e.value,
    });
    notifyListeners();
    return read;
  }

  /// #4945 -- the customers without a name: never ticked, never issued, until they are named.
  Set<String> _unnamed = const {};

  /// Whether [memberId] cannot be issued yet: no name (#4945), or an essential the server names.
  bool needsFix(String memberId) => _unnamed.contains(memberId) || _readiness.needsFix(memberId);

  /// What [memberId] still lacks, as the server's stable keys; a missing name first.
  List<String> customerMissing(String memberId) => [
    if (_unnamed.contains(memberId)) InvoiceMissing.buyerName.wire,
    for (final k in _readiness.customerMissing(memberId))
      if (!_unnamed.contains(memberId) || k != InvoiceMissing.buyerName.wire) k,
  ];

  /// How many customers cannot be issued yet.
  int get needsFixCount => {..._unnamed, for (final id in _readiness.lines.keys) if (_readiness.needsFix(id)) id}.length;

  /// #4945 -- the customers whose name is blank, as last read.
  void unnamedAre(Set<String> memberIds) {
    _unnamed = {...memberIds};
    notifyListeners();
  }

  /// One customer's readiness arrived from read number [read]. An answer of
  /// an older read than the customer's latest is dropped. The person's own
  /// ticks are never changed by a read: whoever needs a fix or is not
  /// verified simply is not in the run.
  void readinessArrived(String memberId, LineReadiness readiness, {required int read}) {
    if (_asked[memberId] != read) return;
    _readiness = _readiness.with_(memberId, readiness);
    notifyListeners();
  }

  /// Ticks or unticks a customer; only a verified customer can be ticked.
  void toggle(String memberId, {required bool on}) {
    if (_busy || (on && !isEligible(memberId))) return;
    on ? _wanted.add(memberId) : _wanted.remove(memberId);
    notifyListeners();
  }

  /// Ticks every verified customer of [free], or none when they all were ticked.
  void toggleAll(Iterable<String> free) {
    if (_busy) return;
    final ids = [for (final id in free) if (isEligible(id)) id];
    final all = ids.isNotEmpty && ids.every(_wanted.contains);
    all ? _wanted.removeAll(ids) : _wanted.addAll(ids);
    notifyListeners();
  }

  void progress(String memberId, MonthLineProgress p) {
    _progress[memberId] = p;
    notifyListeners();
  }

  void started() {
    _busy = true;
    notifyListeners();
  }

  /// The run ended before it issued anything (the month changed, or could not be read again): the page works again.
  void stopped() {
    _busy = false;
    notifyListeners();
  }

  void finished(MonthIssueReport report) {
    _report = report;
    _busy = false;
    _progress.clear();
    notifyListeners();
  }
}
