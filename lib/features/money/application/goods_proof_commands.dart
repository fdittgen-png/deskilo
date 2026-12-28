// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does to the papers that prove goods invoiced without VAT: records one, or takes one back.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/goods_proof.dart';

/// Records and withdraws the proofs of an invoice. Each says whether the server took it, and with which refusal it did not.
class GoodsProofCommands {
  const GoodsProofCommands(this._repository);

  final GoodsProofsRepository _repository;

  /// Keeps the paper [entry] with the invoice [invoiceId].
  Future<CommandOutcome<InvoiceGoodsProofs>> record(String workspaceId, String invoiceId, GoodsProofEntry entry) =>
      runCommand(() => _repository.record(workspaceId, invoiceId, entry), what: 'proof of transport not recorded');

  /// Takes the paper [proofId] back because of [reason].
  Future<CommandOutcome<InvoiceGoodsProofs>> withdraw(String workspaceId, String proofId, String reason) =>
      runCommand(() => _repository.withdraw(workspaceId, proofId, reason), what: 'proof of transport not withdrawn');
}
