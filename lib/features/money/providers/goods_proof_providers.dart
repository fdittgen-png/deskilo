// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The papers that prove goods invoiced without VAT, as the pages read them.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_privacy.dart' show recordingName, recordingReference;
import '../../../core/privacy/recording_providers.dart';
import '../application/goods_proof_commands.dart';
import '../domain/goods_proof.dart';
import 'goods_abroad_providers.dart' show goodsProofsRepositoryProvider;

/// An invoice, by the business it belongs to.
typedef InvoiceKey = ({String workspaceId, String invoiceId});

/// What a person does to the proofs of an invoice.
final goodsProofCommandsProvider = Provider<GoodsProofCommands>(
  (ref) => GoodsProofCommands(ref.watch(goodsProofsRepositoryProvider)),
);

/// The paper [real] as a page shows it while the app is filmed: every name and every free text is an invented one.
GoodsProofRecord _filmed(GoodsProofRecord real) => GoodsProofRecord(
  id: real.id,
  to: real.to,
  kind: real.kind,
  issuer: recordingName(real.issuer, real.issuer),
  reference: recordingReference(real.reference),
  paperOn: real.paperOn,
  note: recordingReference(real.note),
  by: recordingName(real.by, real.by),
  on: real.on,
  withdrawnBy: recordingName(real.withdrawnBy, real.withdrawnBy),
  withdrawnOn: real.withdrawnOn,
  withdrawnReason: recordingReference(real.withdrawnReason),
);

/// The proofs of one invoice. No silent retry: the page offers its own.
final invoiceGoodsProofsProvider = FutureProvider.autoDispose.family<InvoiceGoodsProofs, InvoiceKey>(
  name: 'invoiceGoodsProofsProvider',
  (ref, invoice) async {
    final recording = ref.watch(recordingPrivacyProvider);
    final proofs = await ref.watch(goodsProofsRepositoryProvider).ofInvoice(invoice.workspaceId, invoice.invoiceId);
    if (!recording) return proofs;
    return InvoiceGoodsProofs(
      may: proofs.may,
      asks: proofs.asks,
      ways: proofs.ways,
      records: [for (final r in proofs.records) _filmed(r)],
    );
  },
  retry: (_, _) => null,
);

/// The invoices of a business whose proofs lack something, the earliest day first.
final goodsProofsMissingProvider = FutureProvider.autoDispose.family<List<InvoiceProofsWaiting>, String>(
  name: 'goodsProofsMissingProvider',
  (ref, workspaceId) async {
    final recording = ref.watch(recordingPrivacyProvider);
    final waiting = await ref.watch(goodsProofsRepositoryProvider).missing(workspaceId);
    if (!recording) return waiting;
    return [
      for (final w in waiting)
        (invoiceId: w.invoiceId, number: w.number, customer: recordingName(w.customer, w.customer), day: w.day, due: w.due),
    ];
  },
  retry: (_, _) => null,
);
