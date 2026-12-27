// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The last month of somebody who left, in the Demo, by the rules of the server (the cases of
// supabase/tests/database/1448_last_month_after_leaving.sql): there on one day of it is enough, the day of leaving counts, the
// fee is the one of the first day and none in a pause, the use stays, no later month, and gone from the list once invoiced.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_member_months.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/seed/demo_newcomers_seed.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// The day the Demo is opened on.
final _now = DateTime(2027, 4, 14, 10);

/// The month Iris left in, the one before it and the one after.
const _last = '2027-03', _before = '2027-02', _after = '2027-04';

/// Refused as the server refuses a month of nobody.
final _refused = throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkn04));

/// A business of one member, `ben`, there since January 2027, on whose membership a test acts day by day.
class _Ben {
  _Ben({MemberStatus status = MemberStatus.active, DateTime? joined}) {
    space.otherMembers
      ..clear()
      ..add(
        Member(
          id: 'ben',
          workspaceId: 'ws-1',
          userId: 'user-ben',
          isAdmin: false,
          isOwner: false,
          status: status,
          joinedAt: joined ?? DateTime(2027),
        ),
      );
  }

  final space = FakeWorkspaceRepository();
  late final months = DemoMemberMonths(space);

  /// His status becomes [to] on [day].
  Future<void> on(DateTime day, MemberStatus to) {
    space.termClock = FixedClock(day);
    return space.updateMemberStatus('ben', to);
  }

  /// What of each month of the first half of 2027 may be invoiced: the fee and the use, the use alone, or nothing.
  List<String> get owed => [
    for (var m = 1; m <= 6; m++)
      if (months.billableIn('ben', '2027-0$m', InvoiceKind.full))
        '$m full'
      else if (months.billableIn('ben', '2027-0$m', InvoiceKind.usage))
        '$m usage',
  ];
}

void main() {
  test('Iris left last month and owes that month alone: named beside the members with her last day, and invoiced once', () async {
    final money = DemoFixture.build(now: _now).money;
    Future<List<(String, DateTime?, InvoiceKind, int)>> left(String period, [List<String> ask = const []]) async {
      final month = await money.invoiceQueries.previewMonth(workspaceId: 'ws-1', period: period, memberIds: ask);
      return [for (final l in month.left) (l.name, l.until, l.kind, l.bill!.totalCents)];
    }

    final fee = money.feeBands.singleWhere((b) => b.fromPct < 50 && 50 <= b.toPct).feeCents;
    expect(fee, greaterThan(0));
    expect(await left(_last), [('Iris Moreau', DateTime(2027, 3, demoIrisLastDay), InvoiceKind.full, fee)]);
    expect(await left(_before), isEmpty, reason: 'she joined in March');
    expect(await left(_after), isEmpty, reason: 'she left before April');

    for (final period in [_before, _after]) {
      await expectLater(
        money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: demoIrisMoreau, period: period),
        _refused,
      );
    }
    final id = await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: demoIrisMoreau, period: _last);
    final invoice = money.invoices.singleWhere((i) => i.id == id);
    expect((invoice.memberName, invoice.totalCents), ('Iris Moreau', fee));
    expect(invoice.memberAddress, contains('Pézenas'));
    await expectLater(
      money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: demoIrisMoreau, period: _last),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dki07)),
    );
  });

  test('the run issues nothing for a month after she left', () async {
    final money = DemoFixture.build(now: _now).money;
    await money.billing.sweepBillingInvoices('ws-1');
    expect(money.invoices.where((i) => i.memberId == demoIrisMoreau), isEmpty);
    expect((await money.billing.fetchRunOverview('ws-1')).notIssued.map((r) => r.memberId), isNot(contains(demoIrisMoreau)));
  });

  test('somebody who leaves during the visit owes this month, and no later one', () async {
    final f = DemoFixture.build(now: _now);
    await f.workspaces.updateMemberStatus(demoStudioNord, MemberStatus.exited);
    final months = DemoMemberMonths(f.workspaces);
    expect(months.leftIn(_after).map((l) => (l.memberId, l.until)), [(demoStudioNord, DateTime(2027, 4, 14))]);
    expect(months.leftIn('2027-05'), isEmpty);
    expect(
      months.leftIn(_last).map((l) => l.memberId),
      [demoStudioNord, demoIrisMoreau],
      reason: 'March is still to invoice for both',
    );
    final month = await f.money.invoiceQueries.previewMonth(workspaceId: 'ws-1', period: '2027-05', memberIds: [demoStudioNord]);
    expect(month.bills, isEmpty, reason: 'asked for by name, no later month has a bill');
    await expectLater(
      f.money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: demoStudioNord, period: '2027-05'),
      _refused,
    );
  });

  test('the run keeps what it could not issue for who left, and issues it once the address is there', () async {
    final f = DemoFixture.build(now: _now);
    final money = f.money..billingRules = f.money.billingRules.copyWith(usageAuto: true);
    await f.workspaces.updateMemberStatus(demoStudioNord, MemberStatus.exited);
    Future<Set<(String, String)>> rows() async => {
      for (final r in (await money.billing.fetchRunOverview('ws-1')).notIssued)
        if (r.memberId == demoStudioNord) (r.period, r.kind.name),
    };
    await money.billing.sweepBillingInvoices('ws-1');
    expect(await rows(), {(_after, 'subscription'), (_last, 'usage')}, reason: 'April, whose fee was refused before he left, and the use of March');

    money.invoiceQueries.buyers.missing = (_) => const [];
    await money.billing.sweepBillingInvoices('ws-1');
    expect(await rows(), isEmpty);
    expect(
      {for (final i in money.invoices.where((i) => i.memberId == demoStudioNord)) (i.period, i.kind)},
      {(_after, InvoiceKind.subscription), (_last, InvoiceKind.usage)},
    );
  });

  test('the day of leaving counts, also the first of a month', () async {
    final b = _Ben();
    await b.on(DateTime(2027, 4), MemberStatus.exited);
    expect(b.owed, ['1 full', '2 full', '3 full', '4 full']);
    final last = _Ben();
    await last.on(DateTime(2027, 3, 31), MemberStatus.exited);
    expect(last.owed, ['1 full', '2 full', '3 full']);
  });

  test('in a pause on the first of the month: its use, not its fee; a pause that came later changes nothing', () async {
    final b = _Ben();
    await b.on(DateTime(2027, 2, 20), MemberStatus.paused);
    await b.on(DateTime(2027, 4, 9), MemberStatus.exited);
    expect(b.owed, ['1 full', '2 full', '3 usage', '4 usage']);
    expect(b.months.withoutFee('ben', '2027-04'), isTrue);
    expect(b.months.withoutFee('ben', '2027-02'), isFalse);
    expect(b.months.withoutFee('ben', '2027-05'), isTrue, reason: 'he was gone');

    final first = _Ben();
    await first.on(DateTime(2027, 3), MemberStatus.paused);
    await first.on(DateTime(2027, 3), MemberStatus.exited);
    expect(first.owed, ['1 full', '2 full', '3 usage'], reason: 'the leaving does not hide the pause of that day');
  });

  test('came back and left again: the months between are not owed', () async {
    final b = _Ben();
    await b.on(DateTime(2027, 2, 3), MemberStatus.exited);
    await b.on(DateTime(2027, 4, 20), MemberStatus.pending);
    expect(b.owed, ['1 full', '2 full'], reason: 'asking to come back is not being back');
    b.space.termClock = FixedClock(DateTime(2027, 4, 22));
    await b.space.decideMemberJoin('ben', approve: true);
    await b.on(DateTime(2027, 5, 2), MemberStatus.exited);
    expect(b.owed, ['1 full', '2 full', '4 full', '5 full'], reason: 'back in April, never there in March');
  });

  test('without a day of leaving nothing is owed, nor before somebody joined, nor by whoever never was a member', () async {
    final unknown = _Ben(status: MemberStatus.exited);
    unknown.space.membersLeftOn['ben'] = null;
    expect(unknown.owed, isEmpty);
    expect(unknown.months.leftIn('2027-03'), isEmpty);
    expect(_Ben(status: MemberStatus.pending).owed, isEmpty);
    final short = _Ben(joined: DateTime(2027, 5, 20));
    await short.on(DateTime(2027, 5, 25), MemberStatus.exited);
    expect(short.owed, ['5 full']);
  });
}
