// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4529 -- the service categories kept in memory (the Demo's, and the tests'): the business's own list (none to begin with), under the rules the
// server applies: a name is required, an active name is kept once (case-folded), a code never moves,
// nothing is deleted. What makes a category an activity is kept the same way: a field not named stays, and a word or a
// rule the server would refuse is refused. The kind, the rooms and the people are not looked up: the Demo offers its own.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../../../core/l10n/lexicon.dart';
import '../domain/service_category.dart';
import 'service_activity_row.dart';

class InMemoryServiceCategories implements ServiceCategoryRepository {
  InMemoryServiceCategories();

  /// The Demo's: [workspaceId] already lists [labels], in that order, and [activities] behind them.
  InMemoryServiceCategories.starter(
    String workspaceId,
    List<String> labels, {
    List<ServiceCategory> activities = const [],
  }) {
    _byWorkspace[workspaceId] = [
      for (final (i, label) in labels.indexed)
        ServiceCategory(id: '$workspaceId-cat-s$i', code: 'c_s$i', label: label, sortOrder: (i + 1) * 10, retired: false),
      ...activities,
    ];
  }

  final Map<String, List<ServiceCategory>> _byWorkspace = {};
  int _next = 0;

  /// The categories of [workspaceId] as they stand now.
  List<ServiceCategory> held(String workspaceId) => [...?_byWorkspace[workspaceId]];

  List<ServiceCategory> _of(String workspaceId) => _byWorkspace.putIfAbsent(workspaceId, () => []);

  PostgrestException _refused(String detail) => PostgrestException(message: 'service category: $detail', code: DkCode.dkx04, details: detail);

  @override
  Future<List<ServiceCategory>> categories(String workspaceId) async => [
    for (final c in [..._of(workspaceId)]..sort((a, b) => a.sortOrder != b.sortOrder ? a.sortOrder.compareTo(b.sortOrder) : a.code.compareTo(b.code))) c,
  ];

  /// The largest value of each rule that is a number.
  static const _most = {
    'opens_days': 365,
    'closes_minutes': 10080,
    'cancel_hours': 720,
    'min_participants': 1000,
    'max_places': 100,
    'promote_until_minutes': 10080,
  };

  /// Whether the server takes [value] for the rule [key]; null takes the rule away.
  static bool _ruleFits(Object? key, Object? value) => switch (key) {
    _ when value == null => ActivityRule.values.any((r) => r.key == key),
    'late_cost' || 'no_show_cost' => value == 'credit' || value == 'nothing',
    'waiting_list' => value is bool,
    _ => value is int && value >= 0 && value <= (_most[key] ?? -1),
  };

  /// Refuses what [changes] cannot make of an activity, with the reasons of the server.
  void _check(Map<String, Object?> changes) {
    for (final words in ((changes['words'] as Map?) ?? const <Object?, Object?>{}).values) {
      for (final MapEntry(:key, :value) in (words as Map).entries) {
        final word = value as String?;
        if (lexiconAllowList[key]?.surface != LexiconSurface.sessions || (word != null && (word.trim().isEmpty || word.length > 120))) {
          throw _refused('words_malformed');
        }
      }
    }
    final rules = (changes['rules'] as Map?) ?? const <Object?, Object?>{};
    if (rules.entries.any((r) => !_ruleFits(r.key, r.value))) throw _refused('rules_malformed');
  }

  @override
  Future<ServiceCategory> save(
    String workspaceId, {
    String? id,
    required String label,
    int? sortOrder,
    Map<String, Object?> activity = const {},
    required String requestId,
  }) async {
    final all = _of(workspaceId);
    final at = id == null ? -1 : all.indexWhere((c) => c.id == id);
    if (id != null && at < 0) throw _refused('service_category_unknown');
    final name = label.trim();
    if (name.length > 40) throw _refused('label_too_long');
    if (name.isEmpty) throw _refused('label_required');
    if (name.isNotEmpty && all.any((c) => !c.retired && c.id != id && c.label.trim().toLowerCase() == name.toLowerCase())) {
      throw _refused('label_taken');
    }
    final held = at < 0 ? const ServiceActivity() : all[at].activity;
    _check(activity);
    if (at >= 0) return all[at] = all[at].copyWith(label: name, sortOrder: sortOrder, activity: serviceActivityAfter(held, activity));
    final made = ServiceCategory(
      id: '$workspaceId-cat-${_next++}',
      code: 'c_${(_next + 1000).toRadixString(16)}',
      label: name,
      sortOrder: sortOrder ?? 1000,
      retired: false,
      activity: serviceActivityAfter(held, activity),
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
