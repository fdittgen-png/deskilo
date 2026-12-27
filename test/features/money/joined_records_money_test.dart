// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The money of a person with two records: the one that stays shows the documents and payments of both, each once and under
// the name it was issued with; the joined one shows its own.
import 'package:deskilo/core/parties/joined_records.dart';
import 'package:deskilo/features/money/application/payment_candidates.dart';
import 'package:deskilo/features/money/application/settle_invoices.dart';
import 'package:deskilo/features/money/application/unassigned_money.dart';
import 'package:deskilo/features/money/domain/member_account_queries.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/own_records.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Member _member(String id, {String? into}) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: '',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
  joinedInto: into,
);

Invoice _invoice(String id, String memberId, String name, int day) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: memberId,
  number: id.toUpperCase(),
  issuedAt: DateTime.utc(2026, 9, day),
  period: '2026-09',
  title: 'Invoice',
  lines: const [],
  totalCents: 1000,
  currency: 'EUR',
  memberName: name,
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: '',
  signature: '',
);

/// Remembers which records a ledger was asked for.
class _Ledgers implements MemberAccountQueries {
  final List<Set<String>> asked = [];

  @override
  Future<List<LedgerEntry>> fetchLedger(String memberId, {Set<String> joined = const {}}) async {
    asked.add({memberId, ...joined});
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Ledgers ledgers;

  /// A business where the record b was joined into a, and d stands alone.
  ProviderContainer business() {
    ledgers = _Ledgers();
    final container = ProviderContainer(
      overrides: [
        workspaceMembersProvider.overrideWith(
          (ref) async => ownRecordsOf([_member('a'), _member('b', into: 'a'), _member('d')]),
        ),
        myJoinedRecordsProvider.overrideWith((ref) async => JoinedRecords.none),
        shownInvoicesReadProvider.overrideWith(
          (ref) async => [
            _invoice('i1', 'a', 'Sophie Martin', 1),
            _invoice('i2', 'b', 'S. Martin', 2),
            _invoice('i3', 'd', 'Somebody else', 3),
          ],
        ),
        memberAccountQueriesProvider.overrideWithValue(ledgers),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('the record that stays shows the invoices of both, each once and as issued', () async {
    final theirs = await business().read(memberInvoicesProvider('a').future);
    expect([for (final i in theirs) (i.id, i.memberName)], [('i2', 'S. Martin'), ('i1', 'Sophie Martin')]);
  });

  test('the joined record and a record of its own show only their own', () async {
    final container = business();
    expect([for (final i in await container.read(memberInvoicesProvider('b').future)) i.id], ['i2']);
    expect([for (final i in await container.read(memberInvoicesProvider('d').future)) i.id], ['i3']);
  });

  test('a payment on either record is offered to the invoices of both, and stands once with the one that stays', () {
    const joined = JoinedRecords({'b': 'a'});
    final ledger = [
      for (final (id, member) in const [('p1', 'a'), ('p2', 'b'), ('p3', 'd')])
        LedgerEntry(
          id: id,
          memberId: member,
          kind: LedgerKind.credit,
          category: LedgerCategory.payment,
          amountCents: 1000,
          description: 'Transfer',
          period: '2026-09',
          createdAt: DateTime.utc(2026, 9, 5),
        ),
    ];
    for (final asked in ['a', 'b']) {
      final free = unmatchedPaymentsOf(memberId: asked, ledger: ledger, use: PaymentUse.none, invoices: const [], joined: joined);
      expect({for (final p in free) p.id}, {'p1', 'p2'}, reason: 'asked from $asked');
    }
    final byCustomer = unassignedPaymentsByCustomer(ledger: ledger, use: PaymentUse.none, invoices: const [], joined: joined);
    expect({for (final MapEntry(:key, :value) in byCustomer.entries) key: value.length}, {'a': 2, 'd': 1});
  });

  test('no settlement is offered over both records: each has its own invoices to settle', () {
    final open = [
      for (final (id, member) in const [('i1', 'a'), ('i2', 'a'), ('i3', 'b'), ('i4', 'b')])
        (invoice: _invoice(id, member, 'Sophie Martin', 1), pendingMatch: null),
    ];
    expect([for (final i in settlementCandidates(open, 'a')) i.id], ['i1', 'i2']);
    expect([for (final i in settlementCandidates(open, 'b')) i.id], ['i3', 'i4']);
  });

  test('the ledger of the record that stays is read for both, in one read', () async {
    await business().read(memberLedgerProvider('a').future);
    expect(ledgers.asked, [
      {'a', 'b'},
    ]);
  });
}
