// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4514, #4530 -- the business's lists the drawer reads: its till categories and its cash reasons, each saved as the
// server saves it (a name of its own, a code made once, the built-in reasons named by the app).
import '../../../codes/dk_code.dart';
import 'demo_drawer_rules.dart';
import 'demo_drawer_store.dart';
import 'demo_till_domain.dart';

class DemoDrawerLists {
  DemoDrawerLists(this._s);

  final DemoDrawerStore _s;

  Future<List<TillCategory>> tillCategories(String workspaceId) async =>
      tillCategoriesInOrder(_s.categories);

  Future<TillCategory> saveTillCategory(
    String workspaceId, {
    String? code,
    required String name,
    int? position,
    bool? archived,
  }) async {
    final named = name.trim();
    final problems = checkTillCategory(
      name: named,
      code: code,
      others: _s.categories,
    );
    if (problems.contains(TillCategoryProblem.nameTaken)) {
      throw demoDrawerRefused(
        DkCode.dkl13,
        'another till category has this name',
        reason: 'category_name_taken',
      );
    }
    if (problems.isNotEmpty) {
      throw demoDrawerRefused(
        DkCode.dkl13,
        'a till category has a name of at most 40 characters',
        reason: 'category_name',
      );
    }
    if (code == null) {
      final made = TillCategory(
        code: tillCategoryCodeOf(
          named,
          taken: {for (final c in _s.categories) c.code},
        ),
        name: named,
        position:
            position ??
            _s.categories.fold<int>(
                  0,
                  (m, c) => c.position > m ? c.position : m,
                ) +
                10,
        archived: archived ?? false,
      );
      _s.categories.add(made);
      return made;
    }
    final at = _s.categories.indexOfId(code);
    if (at < 0) {
      throw demoDrawerRefused(
        DkCode.dkg04,
        'not a till category of this business',
        reason: 'till_category',
      );
    }
    final was = _s.categories[at];
    return _s.categories[at] = TillCategory(
      code: code,
      name: named,
      position: position ?? was.position,
      archived: archived ?? was.archived,
    );
  }

  Future<List<CashReason>> cashReasons(String workspaceId) async =>
      [..._s.reasons]..sort((a, b) => a.position.compareTo(b.position));

  Future<CashReason> saveCashReason(
    String workspaceId, {
    String? code,
    required String name,
    required Set<CashReasonProcess> processes,
    int? position,
    bool? archived,
  }) async {
    if (processes.isEmpty) {
      throw demoDrawerRefused(
        DkCode.dkl13,
        'a reason serves at least one process',
        reason: 'reason_process',
      );
    }
    final named = name.trim();
    if (code == null) {
      if (named.isEmpty || named.length > kCashReasonNameMaxLength) {
        throw demoDrawerRefused(
          DkCode.dkl13,
          'a reason of the business has a name',
          reason: 'reason_name',
        );
      }
      final base = cashReasonCodeOf(named);
      var made = base;
      for (var n = 2; _s.reasons.any((r) => r.code == made); n++) {
        made = '${base}_$n';
      }
      final reason = CashReason(
        code: made,
        builtin: false,
        name: named,
        processes: processes,
        archived: archived ?? false,
        position: position ?? 100,
      );
      _s.reasons.add(reason);
      return reason;
    }
    final at = _s.reasons.indexOfId(code);
    if (at < 0) {
      throw demoDrawerRefused(
        DkCode.dkl13,
        'no such reason in this business',
        reason: 'reason_unknown',
      );
    }
    final was = _s.reasons[at];
    if (!was.builtin &&
        (named.isEmpty || named.length > kCashReasonNameMaxLength)) {
      throw demoDrawerRefused(
        DkCode.dkl13,
        'a reason of the business has a name',
        reason: 'reason_name',
      );
    }
    return _s.reasons[at] = CashReason(
      code: was.code,
      builtin: was.builtin,
      name: was.builtin ? null : named,
      processes: processes,
      archived: archived ?? was.archived,
      position: position ?? was.position,
    );
  }
}
