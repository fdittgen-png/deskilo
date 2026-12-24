// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4512 -- the expense categories kept in memory (the Demo's, and the tests'): the five a business starts with (scheduled retired), under the rules the
// server applies: a name is required for one that is not built in, an active name is kept once (case-folded), a code never moves,
// nothing is deleted.
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/expense_category.dart';

class InMemoryExpenseCategories implements ExpenseCategoryRepository {
  final Map<String, List<ExpenseCategory>> _byWorkspace = {};
  int _next = 0;

  List<ExpenseCategory> _of(String workspaceId) => _byWorkspace.putIfAbsent(workspaceId, () => [
    for (final (i, code) in BuiltInExpenseCategory.codes.indexed)
      ExpenseCategory(id: '$workspaceId-cat-$code', code: code, label: '', sortOrder: (i + 1) * 10, builtIn: true, retired: code == BuiltInExpenseCategory.scheduled),
  ]);

  PostgrestException _refused(String detail) => PostgrestException(message: 'expense category: $detail', code: DkCode.dkx01, details: detail);

  /// Refuses a percent of [vat] outside 0 to 100 as the server does, its field named.
  void _refuseVat(CategoryVat vat) {
    final problems = categoryVatProblems(vat);
    if (!problems.rate && !problems.deductible) return;
    throw PostgrestException(
      message: 'the usual VAT of a category lies between 0 and 100 percent',
      code: DkCode.dkg11,
      details: jsonEncode({'field': problems.rate ? 'vat_rate_percent' : 'deductible_percent', 'reason': 'out_of_range'}),
    );
  }

  @override
  Future<List<ExpenseCategory>> categories(String workspaceId) async => [
    for (final c in [..._of(workspaceId)]..sort((a, b) => a.sortOrder != b.sortOrder ? a.sortOrder.compareTo(b.sortOrder) : a.code.compareTo(b.code))) c,
  ];

  @override
  Future<ExpenseCategory> save(String workspaceId, {String? id, required String label, int? sortOrder, CategoryVat? vat, required String requestId}) async {
    final all = _of(workspaceId);
    final at = id == null ? -1 : all.indexWhere((c) => c.id == id);
    if (id != null && at < 0) throw _refused('expense_category_unknown');
    final name = label.trim();
    final builtIn = at >= 0 && all[at].builtIn;
    if (name.length > 80) throw _refused('label_too_long');
    if (name.isEmpty && !builtIn) throw _refused('label_required');
    if (name.isNotEmpty && all.any((c) => !c.retired && c.id != id && c.label.trim().toLowerCase() == name.toLowerCase())) {
      throw _refused('label_taken');
    }
    if (vat != null) _refuseVat(vat);
    if (at >= 0) return all[at] = all[at].copyWith(label: name, sortOrder: sortOrder, vat: vat);
    final made = ExpenseCategory(
      id: '$workspaceId-cat-${_next++}',
      code: 'c_${(_next + 1000).toRadixString(16)}',
      label: name,
      sortOrder: sortOrder ?? 1000,
      builtIn: false,
      retired: false,
      vatRatePercent: vat?.ratePercent,
      deductiblePercent: vat?.deductiblePercent,
    );
    all.add(made);
    return made;
  }

  @override
  Future<ExpenseCategory> setRetired(String workspaceId, String id, {required bool retired, required String requestId}) async {
    final all = _of(workspaceId);
    final at = all.indexWhere((c) => c.id == id);
    if (at < 0) throw _refused('expense_category_unknown');
    final c = all[at];
    if (!retired && c.retired && c.label.trim().isNotEmpty && all.any((o) => !o.retired && o.id != id && o.label.trim().toLowerCase() == c.label.trim().toLowerCase())) {
      throw _refused('label_taken');
    }
    return all[at] = c.copyWith(retired: retired);
  }
}
