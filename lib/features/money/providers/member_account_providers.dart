// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- a member's account as the money screens read it: their statement, ledger, payment intents and invoices, and the signed-in member's own account.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/trace/traced.dart';
import '../domain/member_account.dart';
import '../domain/payment_intent.dart';
import '../domain/statement.dart';
import 'money_queries_providers.dart';
import 'money_workspace_seam.dart';
import 'recorded_invoices.dart';

part 'member_account_providers.g.dart';

/// The signed-in member's statement for a period ('yyyy-MM').
@riverpod
Future<Statement?> myStatement(Ref ref, String period) async {
  // #1218 — the repository is watched BEFORE the gap: a bare `ref.watch`
  // after an await throws if the provider was disposed while in flight.
  final repository = ref.watch(memberAccountQueriesProvider);
  final member = await ref.watch(myMemberProvider.future);
  if (member == null) return null;
  return repository.fetchStatement(member.id, period);
}

/// The signed-in member's full ledger, newest first.
@riverpod
Future<List<LedgerEntry>> myLedger(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap: a bare `ref.watch`
  // after an await throws if the provider was disposed while in flight.
  final repository = ref.watch(memberAccountQueriesProvider);
  final joinedRead = ref.watch(joinedRecordsProvider.future)..ignore();
  final member = await ref.watch(myMemberProvider.future);
  if (member == null) return const [];
  return repository.fetchLedger(member.id, joined: (await joinedRead).recordsOf(member.id));
}

/// #1637 — the signed-in member's own online-payment attempts, newest
/// first. A session the provider never confirmed is PENDING and a
/// refused one FAILED; neither is paid, which only the ledger credit the
/// webhook posts can say. Keyed on the workspace and the member, so a
/// switch of either drops the previous account's rows instead of
/// showing them under the next one.
@riverpod
Future<List<PaymentIntent>> myPaymentIntents(Ref ref) async {
  final repository = ref.watch(paymentGatewayRepositoryProvider);
  final memberAnswer = ref.watch(myMemberProvider.future)..ignore();
  final joinedRead = ref.watch(joinedRecordsProvider.future)..ignore();
  final workspaceId = await currentWorkspaceId(ref);
  final member = await memberAnswer;
  if (workspaceId == null || member == null) return const [];
  final records = (await joinedRead).recordsOf(member.id);
  final intents = await repository.fetchPaymentIntents(workspaceId);
  return [
    for (final i in intents)
      if (records.contains(i.memberId)) i,
  ];
}

/// ONE MEMBER's money, for the dossier on their profile (#704).
///
/// The `my*` providers above answer "mine"; these answer "theirs", and
/// the server decides whether the asker may know. `member_account`,
/// `member_statement` and the RLS on `ledger_entries` / `invoices` all
/// apply the same rule — self, or an admin of that workspace — so these
/// providers add no authority of their own. The UI gate that hides the
/// card is a courtesy, not the boundary.
@riverpod
Future<MemberAccount> memberAccount(Ref ref, String memberId) => traced(
  'money',
  'member account',
  () => ref.read(memberAccountQueriesProvider).fetchMemberAccount(memberId),
  source: memberAccountProvider.name,
);

/// One member's statement for a period ('yyyy-MM').
@riverpod
Future<Statement?> memberStatement(Ref ref, String memberId, String period) =>
    traced(
      'money',
      'member statement',
      () => ref
          .read(memberAccountQueriesProvider)
          .fetchStatement(memberId, period),
      source: memberStatementProvider.name,
    );

/// One member's ledger, newest first — where their PAYMENTS are.
@riverpod
Future<List<LedgerEntry>> memberLedger(Ref ref, String memberId) => traced(
  'money',
  'member ledger',
  () async {
    final accounts = ref.read(memberAccountQueriesProvider);
    final joined = await ref.watch(joinedRecordsProvider.future);
    return accounts.fetchLedger(memberId, joined: joined.recordsOf(memberId));
  },
  source: memberLedgerProvider.name,
);

/// One member's invoices, newest first, with those of the records joined
/// into theirs.
///
/// Filtered from the workspace list rather than fetched per member: an
/// admin already holds all of them, and a plain member's copy already
/// contains only their own — RLS saw to that before it arrived.
@riverpod
Future<List<Invoice>> memberInvoices(Ref ref, String memberId) async {
  final joinedRead = ref.watch(joinedRecordsProvider.future)..ignore();
  final all = await ref.watch(shownInvoicesReadProvider);
  final records = (await joinedRead).recordsOf(memberId);
  return [
    for (final invoice in all)
      if (records.contains(invoice.memberId)) invoice,
  ]..sort((a, b) => b.issuedAt.compareTo(a.issuedAt));
}

/// The member's REAL cross-month position (#512): credit on account,
/// open remainders from any month, refunds due, net. Watches the
/// archive, the matches and the ledger so every settlement action
/// refreshes it.
@Riverpod(keepAlive: true)
Future<MemberAccount> myAccount(Ref ref) async {
  final member = await ref.watch(myMemberProvider.future);
  if (member == null) return MemberAccount.empty;
  // No internal provider watches: double subscriptions (widget +
  // provider) trip Riverpod's pause bookkeeping when a screen hides.
  // Mutation sites invalidate this provider explicitly instead
  // (invalidateBookingData + the invoice actions).
  return ref.read(memberAccountQueriesProvider).fetchMemberAccount(member.id);
}
