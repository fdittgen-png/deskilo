// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The people a bank movement names, while the app is being filmed.
import '../../../core/privacy/recording_privacy.dart';
import '../domain/bank/bank_records.dart';

/// [line] with the customers it names replaced by invented people: who paid it, who declared the payment it is attached
/// to or those offered for it, and who got the refunds offered. The key is the member's, as in the lists of names, so
/// one person has one invented name everywhere; an empty name stays empty.
StoredBankLine recordingBankLine(StoredBankLine line) {
  // a name without a member still has to be hidden: the movement or the payment stands for the person then
  String shown(String? memberId, String other, String real) =>
      recordingName(memberId == null || memberId.isEmpty ? other : memberId, real);
  DeclaredPayment hidden(DeclaredPayment p) => p.withPayer(shown(p.memberId, p.id, p.payer));
  final declared = line.declaredPayment;
  return line.copyWith(
    paymentMemberName: shown(line.paymentMemberId, line.id, line.paymentMemberName),
    declared: declared == null ? null : (payment: hidden(declared)),
    declaredCandidates: [for (final p in line.declaredCandidates) hidden(p)],
    // a refund names its customer without saying which member it is: the credit note stands for the person
    refundCandidates: [for (final r in line.refundCandidates) r.withCustomer(recordingName(r.invoiceId, r.customer))],
  );
}
