// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4534 (WS-09) -- what a business keeps on record about its own processing, when it keeps a record at all: its retention
// policies (a period and the basis for it) and its data stores (what holds personal data, for what purpose, kept under which
// policy). Each has an identity and is retired, never deleted: a privacy notice or a retention hold that named a policy keeps
// naming it. A business that keeps none writes its retention in words, as before.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// The longest period a policy names, in months (100 years).
const _maxRetentionMonths = 1200;

/// The longest name of a policy or a store.
const maxPrivacyRecordName = 120;

/// The longest basis of a policy or purpose of a store.
const maxPrivacyRecordText = 500;

/// A retention policy of a business: how long what it covers is kept, and why.
class RetentionPolicy {
  const RetentionPolicy({
    required this.id,
    required this.name,
    required this.periodMonths,
    required this.basis,
    this.retired = false,
  });

  factory RetentionPolicy.fromJson(Object? json) => RetentionPolicy.read(JsonReader.of(json, context: 'retention_policies'));

  /// Read through [r]: a row of the table, or the policy a notice names.
  factory RetentionPolicy.read(JsonReader r) {
    return RetentionPolicy(
      id: r.string('id'),
      name: r.stringOr('name'),
      periodMonths: r.intOrNull('period_months'),
      basis: r.stringOr('basis'),
      retired: r.boolOr('retired', fallback: false) || r.stringOrNull('retired_at') != null,
    );
  }

  final String id;
  final String name;

  /// The period in months; null = as long as the basis says (a contract's term, a claim's limitation).
  final int? periodMonths;

  /// The basis of the period: the law, the contract or the reason that sets it.
  final String basis;

  /// Retired: not offered to a new notice, hold or store, kept on those that name it.
  final bool retired;
}

/// A data store of a business: a place personal data is kept, for a purpose, under a policy.
class PrivacyDataStore {
  const PrivacyDataStore({
    required this.id,
    required this.name,
    required this.purpose,
    this.policyId,
    this.retired = false,
  });

  factory PrivacyDataStore.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'privacy_data_stores');
    return PrivacyDataStore(
      id: r.string('id'),
      name: r.stringOr('name'),
      purpose: r.stringOr('purpose'),
      policyId: r.stringOrNull('retention_policy_id'),
      retired: r.boolOr('retired', fallback: false) || r.stringOrNull('retired_at') != null,
    );
  }

  final String id;
  final String name;
  final String purpose;

  /// The policy its data is kept under; null = none recorded.
  final String? policyId;
  final bool retired;
}

/// What is wrong with a policy or a store as typed, before the server is asked.
enum PrivacyRecordProblem {
  /// A name is 1 to [maxPrivacyRecordName] characters.
  name,

  /// A period is a whole number of months, 1 to [_maxRetentionMonths].
  period,

  /// A basis or a purpose is 1 to [maxPrivacyRecordText] characters.
  text,

  /// The policy is not an active policy of the business.
  policy,

  /// Anything else: no right, no connection, a record that is not the business's.
  failed,
}

/// Why [name], [periodText] and [basis] do not make a policy, or null when they do.
PrivacyRecordProblem? retentionPolicyProblem(String name, String periodText, String basis) {
  final period = periodText.trim();
  final months = int.tryParse(period);
  return switch (()) {
    _ when _blankOrLong(name, maxPrivacyRecordName) => PrivacyRecordProblem.name,
    _ when period.isNotEmpty && (months == null || months < 1 || months > _maxRetentionMonths) => PrivacyRecordProblem.period,
    _ when _blankOrLong(basis, maxPrivacyRecordText) => PrivacyRecordProblem.text,
    _ => null,
  };
}

/// Why [name] and [purpose] do not make a store, or null when they do.
PrivacyRecordProblem? dataStoreProblem(String name, String purpose) => _blankOrLong(name, maxPrivacyRecordName)
    ? PrivacyRecordProblem.name
    : _blankOrLong(purpose, maxPrivacyRecordText)
    ? PrivacyRecordProblem.text
    : null;

bool _blankOrLong(String text, int max) => text.trim().isEmpty || text.trim().length > max;

/// Reads and keeps the privacy records of a business.
abstract interface class PrivacyRecordRepository {
  /// Every policy, active and retired.
  Future<List<RetentionPolicy>> policies(String workspaceId);

  /// Every data store, active and retired.
  Future<List<PrivacyDataStore>> stores(String workspaceId);

  /// A new policy ([id] null) or the new words of [id].
  Future<void> savePolicy(
    String workspaceId, {
    String? id,
    required String name,
    required int? periodMonths,
    required String basis,
    required String requestId,
  });

  /// A new store ([id] null) or the new words and policy of [id].
  Future<void> saveStore(
    String workspaceId, {
    String? id,
    required String name,
    required String purpose,
    required String? policyId,
    required String requestId,
  });

  /// Retires the policy [id], or brings it back.
  Future<void> setPolicyRetired(String workspaceId, String id, {required bool retired, required String requestId});

  /// Retires the store [id], or brings it back.
  Future<void> setStoreRetired(String workspaceId, String id, {required bool retired, required String requestId});
}
