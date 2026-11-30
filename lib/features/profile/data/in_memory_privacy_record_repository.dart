// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4534 -- the privacy records kept in memory (the Demo's, and the tests'), under the rules the server applies: the words checked,
// a store names an active policy of its business or none, nothing deleted.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/privacy_records.dart';

class InMemoryPrivacyRecords implements PrivacyRecordRepository {
  InMemoryPrivacyRecords() : _seeded = false;

  /// The Demo's: every business starts with what it keeps invoices and member files for, and where the member files live.
  InMemoryPrivacyRecords.starter() : _seeded = true;

  final bool _seeded;

  void _seed(String workspaceId) {
    final books = RetentionPolicy(
      id: '$workspaceId-policy-${_next++}',
      name: 'Invoices and receipts',
      periodMonths: 120,
      basis: 'Commercial and tax law: ten years after the end of the year',
    );
    final members = RetentionPolicy(
      id: '$workspaceId-policy-${_next++}',
      name: 'Member accounts',
      periodMonths: null,
      basis: 'The membership, then the limitation period of its claims',
    );
    _policies[workspaceId] = [books, members];
    _stores[workspaceId] = [
      PrivacyDataStore(id: '$workspaceId-store-${_next++}', name: 'Member files', purpose: 'Running the memberships', policyId: members.id),
      PrivacyDataStore(id: '$workspaceId-store-${_next++}', name: 'Invoice archive', purpose: 'Keeping the invoices the law asks for', policyId: books.id),
    ];
  }

  final Map<String, List<RetentionPolicy>> _policies = {};
  final Map<String, List<PrivacyDataStore>> _stores = {};
  int _next = 0;

  List<RetentionPolicy> _policiesOf(String workspaceId) {
    if (_seeded && !_policies.containsKey(workspaceId)) _seed(workspaceId);
    return _policies.putIfAbsent(workspaceId, () => []);
  }

  List<PrivacyDataStore> _storesOf(String workspaceId) {
    if (_seeded && !_policies.containsKey(workspaceId)) _seed(workspaceId);
    return _stores.putIfAbsent(workspaceId, () => []);
  }

  PostgrestException _refused(String detail) =>
      PostgrestException(message: 'privacy record: $detail', code: DkCode.dkx06, details: detail);

  int _at<T>(List<T> all, String id, String Function(T) idOf) {
    final at = all.indexWhere((r) => idOf(r) == id);
    if (at < 0) throw _refused('record_unknown');
    return at;
  }

  @override
  Future<List<RetentionPolicy>> policies(String workspaceId) async => [..._policiesOf(workspaceId)];

  @override
  Future<List<PrivacyDataStore>> stores(String workspaceId) async => [..._storesOf(workspaceId)];

  @override
  Future<void> savePolicy(
    String workspaceId, {
    String? id,
    required String name,
    required int? periodMonths,
    required String basis,
    required String requestId,
  }) async {
    final problem = retentionPolicyProblem(name, periodMonths?.toString() ?? '', basis);
    if (problem != null) throw _refused(problem.name);
    final all = _policiesOf(workspaceId);
    final made = RetentionPolicy(
      id: id ?? '$workspaceId-policy-${_next++}',
      name: name.trim(),
      periodMonths: periodMonths,
      basis: basis.trim(),
    );
    if (id == null) {
      all.add(made);
    } else {
      final at = _at(all, id, (p) => p.id);
      all[at] = RetentionPolicy(
        id: id,
        name: made.name,
        periodMonths: periodMonths,
        basis: made.basis,
        retired: all[at].retired,
      );
    }
  }

  @override
  Future<void> saveStore(
    String workspaceId, {
    String? id,
    required String name,
    required String purpose,
    required String? policyId,
    required String requestId,
  }) async {
    final problem = dataStoreProblem(name, purpose);
    if (problem != null) throw _refused(problem.name);
    final all = _storesOf(workspaceId);
    final kept = id == null ? null : all[_at(all, id, (s) => s.id)];
    if (policyId != null && policyId != kept?.policyId &&
        !_policiesOf(workspaceId).any((p) => p.id == policyId && !p.retired)) {
      throw _refused('policy');
    }
    final made = PrivacyDataStore(
      id: id ?? '$workspaceId-store-${_next++}',
      name: name.trim(),
      purpose: purpose.trim(),
      policyId: policyId,
      retired: kept?.retired ?? false,
    );
    if (id == null) {
      all.add(made);
    } else {
      all[_at(all, id, (s) => s.id)] = made;
    }
  }

  @override
  Future<void> setPolicyRetired(String workspaceId, String id, {required bool retired, required String requestId}) async {
    final all = _policiesOf(workspaceId);
    final p = all[_at(all, id, (p) => p.id)];
    all[_at(all, id, (p) => p.id)] = RetentionPolicy(
      id: p.id,
      name: p.name,
      periodMonths: p.periodMonths,
      basis: p.basis,
      retired: retired,
    );
  }

  @override
  Future<void> setStoreRetired(String workspaceId, String id, {required bool retired, required String requestId}) async {
    final all = _storesOf(workspaceId);
    final s = all[_at(all, id, (s) => s.id)];
    all[_at(all, id, (s) => s.id)] = PrivacyDataStore(
      id: s.id,
      name: s.name,
      purpose: s.purpose,
      policyId: s.policyId,
      retired: retired,
    );
  }
}
