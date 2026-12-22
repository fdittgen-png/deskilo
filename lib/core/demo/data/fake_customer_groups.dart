// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customer groups in memory: the Demo and the tests read this, with the
// server's own rules (the right, a code unique whatever its case, the revision,
// a billing customer only, an archived group given to no other). A refusal
// carries the server's code, so the commands word it as they word the server's.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/customer_group.dart';
import '../../codes/dk_code.dart';
import '../../text/collation.dart';

/// The customer groups of the Demo's businesses.
class FakeCustomerGroupRepository implements CustomerGroupRepository {
  FakeCustomerGroupRepository({required this.mayManage, required this.isCustomer});

  /// Whether the signed-in person manages the billing customers.
  final bool Function() mayManage;

  /// Whether a subject is a billing customer of a business.
  final bool Function(String workspaceId, String subjectId) isCustomer;

  final Map<String, Map<String, CustomerGroup>> _groups = {};
  final Map<String, String> _groupOf = {};
  final Map<String, CustomerGroup> _done = {};
  int _next = 1;

  /// An error the next call raises, once (a refusal or a transport failure).
  Object? failNext;

  Map<String, CustomerGroup> _of(String workspaceId) => _groups.putIfAbsent(workspaceId, () => {});

  /// The group [subjectId] is in, as it stands now; null for none.
  CustomerGroup? groupOf(String workspaceId, String subjectId) => _of(workspaceId)[_groupOf[subjectId]];

  /// Adds [group] to [workspaceId] with the customers [members] in it.
  void seed(String workspaceId, CustomerGroup group, {List<String> members = const []}) {
    _of(workspaceId)[group.id] = group;
    for (final subjectId in members) {
      _groupOf[subjectId] = group.id;
    }
  }

  Never _refuse(String code, [String? detail]) =>
      throw PostgrestException(message: 'customer group: $code', code: code, details: detail);

  void _check() {
    final failure = failNext;
    failNext = null;
    if (failure != null) Error.throwWithStackTrace(failure, StackTrace.current);
    if (!mayManage()) _refuse(DkCode.dkn01);
  }

  /// The group [id] of [workspaceId] at [revision]; an unknown one and an old revision are refused.
  CustomerGroup _at(String workspaceId, String id, int revision) {
    final held = _of(workspaceId)[id] ?? _refuse(DkCode.dku12);
    if (held.revision != revision) _refuse(DkCode.dku05);
    return held;
  }

  @override
  Future<List<CustomerGroup>> groups(String workspaceId) async => _of(workspaceId).values.toList()
    ..sort((a, b) => a.archived == b.archived ? compareNames(a.name, b.name) : (a.archived ? 1 : -1));

  @override
  Future<CustomerGroup> save(
    String workspaceId, {
    CustomerGroup? existing,
    required String code,
    required String name,
    required String requestId,
  }) async {
    _check();
    if (_done[requestId] case final done?) return done;
    final broken = validateCustomerGroup(code: code, name: name).keys;
    if (broken.isNotEmpty) _refuse(DkCode.dku10, broken.first);
    final held = existing == null ? null : _at(workspaceId, existing.id, existing.revision);
    final wanted = code.trim().toLowerCase();
    if (_of(workspaceId).values.any((g) => g.id != held?.id && g.code.toLowerCase() == wanted)) {
      _refuse(DkCode.dku11);
    }
    final saved = CustomerGroup(
      id: held?.id ?? 'customer-group-${_next++}',
      code: code.trim(),
      name: name.trim(),
      archived: held?.archived ?? false,
      revision: (held?.revision ?? 0) + 1,
    );
    return _done[requestId] = _of(workspaceId)[saved.id] = saved;
  }

  @override
  Future<void> setArchived(
    String workspaceId,
    CustomerGroup group, {
    required bool archived,
    required String requestId,
  }) async {
    _check();
    final held = _at(workspaceId, group.id, group.revision);
    _of(workspaceId)[held.id] = CustomerGroup(
      id: held.id,
      code: held.code,
      name: held.name,
      archived: archived,
      revision: held.revision + 1,
    );
  }

  @override
  Future<void> give(String workspaceId, String subjectId, String? groupId) async {
    _check();
    if (!isCustomer(workspaceId, subjectId)) _refuse(DkCode.dku04);
    if (groupId == null) {
      _groupOf.remove(subjectId);
      return;
    }
    final group = _of(workspaceId)[groupId] ?? _refuse(DkCode.dku12);
    if (group.archived && _groupOf[subjectId] != groupId) _refuse(DkCode.dku13);
    _groupOf[subjectId] = groupId;
  }
}
