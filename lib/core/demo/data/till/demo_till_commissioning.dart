// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4932 -- the Demo's commissioning acts, kept in memory. The Demo's businesses declare no fiscal register, so their
// tills need no commissioning; what the owner records is kept as the server keeps it, never changed in place.
import 'demo_till_domain.dart';

class DemoTillCommissioning implements TillCommissioningPort {
  /// What was recorded, newest last: `kind` with its till, reference and release; an exemption; a reopening.
  final List<Map<String, Object?>> records = [];

  @override
  Future<void> recordEvidence(
    String workspaceId, {
    required String kind,
    required String reference,
    String? tillId,
    String? release,
    DateTime? validUntil,
  }) async {
    if (reference.trim().isEmpty) {
      throw ArgumentError.value(
        reference,
        'reference',
        'evidence is recorded with its reference',
      );
    }
    records.add({
      'kind': kind,
      'till_id': tillId,
      'reference': reference.trim(),
      'release': release,
      'valid_until': validUntil,
    });
  }

  @override
  Future<void> grantExemption(
    String workspaceId, {
    required String basis,
    required DateTime expiresAt,
  }) async {
    if (basis.trim().isEmpty) {
      throw ArgumentError.value(basis, 'basis', 'an exemption names its basis');
    }
    records.add({
      'kind': 'exemption',
      'basis': basis.trim(),
      'expires_at': expiresAt,
    });
  }

  @override
  Future<void> setMode(
    String workspaceId, {
    required TillCommissioningMode mode,
    String? release,
  }) async {
    records.add({'kind': 'mode', 'mode': mode.wire, 'release': release});
  }

  @override
  Future<void> reopenOutage(
    String workspaceId, {
    required String outageId,
    required String reason,
  }) async {
    if (reason.trim().isEmpty) {
      throw ArgumentError.value(
        reason,
        'reason',
        'selling is reopened with a reason',
      );
    }
    records.add({
      'kind': 'reopening',
      'outage_id': outageId,
      'reason': reason.trim(),
    });
  }
}
