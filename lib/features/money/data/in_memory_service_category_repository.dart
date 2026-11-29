// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4529 -- the service categories kept in memory (the Demo's, and the tests'): the business's own list (none to begin with), under the rules the
// server applies: a name is required, an active name is kept once (case-folded), a code never moves,
// nothing is deleted.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/service_category.dart';

class InMemoryServiceCategories implements ServiceCategoryRepository {
  InMemoryServiceCategories();

  /// The Demo's: [workspaceId] already lists [labels], in that order.
  InMemoryServiceCategories.starter(String workspaceId, List<String> labels) {
    _byWorkspace[workspaceId] = [
      for (final (i, label) in labels.indexed)
        ServiceCategory(id: '$workspaceId-cat-s$i', code: 'c_s$i', label: label, sortOrder: (i + 1) * 10, retired: false),
    ];
  }

  final Map<String, List<ServiceCategory>> _byWorkspace = {};
  int _next = 0;

  List<ServiceCategory> _of(String workspaceId) => _byWorkspace.putIfAbsent(workspaceId, () => []);

  PostgrestException _refused(String detail) => PostgrestException(message: 'service category: $detail', code: DkCode.dkx04, details: detail);

  @override
  Future<List<ServiceCategory>> categories(String workspaceId) async => [
    for (final c in [..._of(workspaceId)]..sort((a, b) => a.sortOrder != b.sortOrder ? a.sortOrder.compareTo(b.sortOrder) : a.code.compareTo(b.code))) c,
  ];

  @override
  Future<ServiceCategory> save(String workspaceId, {String? id, required String label, int? sortOrder, required String requestId}) async {
    final all = _of(workspaceId);
    final at = id == null ? -1 : all.indexWhere((c) => c.id == id);
    if (id != null && at < 0) throw _refused('service_category_unknown');
    final name = label.trim();
    if (name.length > 40) throw _refused('label_too_long');
    if (name.isEmpty) throw _refused('label_required');
    if (name.isNotEmpty && all.any((c) => !c.retired && c.id != id && c.label.trim().toLowerCase() == name.toLowerCase())) {
      throw _refused('label_taken');
    }
    if (at >= 0) return all[at] = all[at].copyWith(label: name, sortOrder: sortOrder);
    final made = ServiceCategory(
      id: '$workspaceId-cat-${_next++}',
      code: 'c_${(_next + 1000).toRadixString(16)}',
      label: name,
      sortOrder: sortOrder ?? 1000,
      retired: false,
    );
    all.add(made);
    return made;
  }

  @override
  Future<ServiceCategory> setRetired(String workspaceId, String id, {required bool retired, required String requestId}) async {
    final all = _of(workspaceId);
    final at = all.indexWhere((c) => c.id == id);
    if (at < 0) throw _refused('service_category_unknown');
    final c = all[at];
    if (!retired && c.retired && c.label.trim().isNotEmpty && all.any((o) => !o.retired && o.id != id && o.label.trim().toLowerCase() == c.label.trim().toLowerCase())) {
      throw _refused('label_taken');
    }
    return all[at] = c.copyWith(retired: retired);
  }
}
