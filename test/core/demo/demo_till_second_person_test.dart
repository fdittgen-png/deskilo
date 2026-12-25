// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo keeps the rule on a second person at the till as the server does: above the business's limit a refund and a
// cash difference are refused until somebody else who holds the right types their PIN for that very request; the refunds
// of one sale count together; five wrong PINs lock; the only holder goes on alone and it is recorded. The Demo begins
// with one approved refund at the front counter and one close the grocer decided alone.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_saturday.dart';
import 'package:deskilo/core/demo/data/demo_till_second_person.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart' show DemoDecider;
import 'package:deskilo/core/demo/data/till/demo_second_person.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_pick.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/routing/demo_space_till_ports.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_second_person.dart';
import 'package:deskilo/features/money/providers/till_second_person_providers.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_outbox_journeys.dart' show withDemoSession;

const _all = {'recordOutgoingPayments', 'viewFinances'};
const DemoDecider _me = (id: 'me', name: 'Ada', rights: _all);
const DemoDecider _sam = (id: 'sam', name: 'Sam', rights: _all);
final _refused = throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkl24));

/// A till with its drawer in a business of [people] that wants a second person above 50.00 back and 10.00 of
/// difference; the entries of its log are kept in [record].
({DemoTill till, DemoTillDrawer drawer, List<Map<String, Object?>> record}) _business(List<DemoDecider> people) {
  final record = <Map<String, Object?>>[];
  final drawer = DemoTillDrawer();
  final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20, drawer: drawer, clock: () => DateTime.utc(2026, 12, 2, 10));
  drawer.second
    ..me = (() => 'me')
    ..countPin = till.demoCountPin
    ..record = ((_, payload) => record.add(payload))
    ..rule = ((a) => (mode: 'above', limitMinor: a == TillSecondPersonAction.refund ? 5000 : 1000))
    ..facts = ((_) async =>
        (people: people, limitUnits: 0, checkerUnits: 0, settingsOn: true, testSide: false, practises: false, now: DateTime.utc(2026, 12, 2)));
  return (till: seedDemoSaturday(till), drawer: drawer, record: record);
}

/// The Saturday basket of 53.40 brought back; its correction.
Future<CounterBookReceipt> _back(DemoTill till) async {
  await till.takeBackWhole('ws', 'back', 'demo-receipt-saturday-3', reason: 'returned');
  return till.lastReceipt;
}

void main() {
  // the settings are read from the app's own files
  TestWidgetsFlutterBinding.ensureInitialized();

  test('refunds of one sale count together: the one that passes the limit needs a PIN, used once and for that request', () async {
    final x = _business(const [_me, _sam]);
    final second = x.drawer.second;
    final back = await _back(x.till);
    Future<void> refund(String id, int minor, [String? approval]) =>
        x.till.refund('ws', requestId: id, correctionId: back.id, parts: [CounterRefundPart(kind: 'other', amountMinor: minor)], approvalId: approval);
    TillSecondPersonAsk ask(String id) =>
        TillSecondPersonAsk(requestId: id, action: TillSecondPersonAction.refund, subjectId: back.id, amountMinor: 1000);

    await refund('r1', 4200);
    await expectLater(refund('r2', 1000), _refused);
    expect(x.till.lastReceipt.refundedMinor, 4200, reason: 'a refused refund gives nothing back');
    final who = (await second.secondPersons('ws', TillSecondPersonAction.refund)).single;
    expect((who.memberId, who.name), ('sam', 'Sam (PIN ${DemoSecondPerson.pin})'), reason: 'never oneself');
    expect(await second.approveSecond('ws', ask('r2'), approverMemberId: 'me', pin: DemoSecondPerson.pin), isA<TillApprovalRefused>());
    final approved = await second.approveSecond('ws', ask('r2'), approverMemberId: 'sam', pin: DemoSecondPerson.pin) as TillApproved;
    await expectLater(refund('other', 1000, approved.approvalId), _refused);
    await refund('r2', 1000, approved.approvalId);
    expect(x.till.lastReceipt.refundedMinor, 5200);
    expect(second.approvals.single.used, isTrue);
    expect(x.record, isEmpty);
  });

  test('five wrong PINs lock the second person, the right one too', () async {
    final x = _business(const [_me, _sam]);
    const ask = TillSecondPersonAsk(requestId: 'r', action: TillSecondPersonAction.refund, subjectId: 's', amountMinor: 1);
    Future<TillApprovalRefusal> type(String pin) async =>
        (await x.drawer.second.approveSecond('ws', ask, approverMemberId: 'sam', pin: pin) as TillApprovalRefused).reason;
    for (var i = 0; i < 5; i++) {
      expect(await type('0000'), TillApprovalRefusal.wrongPin);
    }
    expect(await type(DemoSecondPerson.pin), TillApprovalRefusal.locked);
  });

  test('a close above the limit: refused, then alone for the only holder, with an entry in the log', () async {
    Future<DrawerClosed> close(DemoTillDrawer drawer, String id, int minor) async {
      final open = await drawer.openSession('ws', requestId: 'open-$id', tillId: 'demo-till-front', floatMinor: 5000);
      return drawer.closeSession('ws', requestId: id, sessionId: open.sessionId, count: DrawerCount(countedMinor: minor, bankedMinor: 0, differenceReason: 'other'));
    }

    final two = _business(const [_me, _sam]);
    expect((await close(two.drawer, 'small', 4000)).decidedAlone, isFalse, reason: '10.00 is not above 10.00');
    await expectLater(close(two.drawer, 'big', 3999), _refused);
    final alone = _business(const [_me, (id: 'x', name: 'X', rights: {'recordOutgoingPayments'})]);
    expect((await close(alone.drawer, 'big', 3800)).decidedAlone, isTrue);
    expect(alone.record.single, containsPair('what', 'cash_difference'));
    expect(alone.record.single, containsPair('amount_cents', -1200));
    expect(alone.record.single, containsPair('limit_cents', 1000));
  });

  test('the Demo begins with an approved refund in Leipzig and an entry of the grocer who decided alone', () async {
    final fixture = DemoFixture.build();
    final till = demoTills(fixture, demoSpacesOf((key) => DemoTillDrawer(currency: key.currency))).at(DemoSpaceKey.leipzig);
    await pumpEventQueue();
    final back = (await till.book(DemoSpaceKey.leipzig.id)).issued.firstWhere((r) => r.isCorrection);
    expect((back.totalMinor, back.refundedMinor), (890, 890));
    final given = till.drawer!.second.approvals.single;
    expect((given.ask.subjectId, given.ask.amountMinor, given.approvedBy, given.used), (back.id, 890, 'Jonas Becker', true));

    // 12.00 short in the shop: in its log and for the audit trail
    final entry = demoDecidedAloneAtTill(fixture.space(DemoSpaceKey.shop).events).single;
    expect((entry.action, entry.amountMinor, entry.limitMinor), (TillSecondPersonAction.cashDifference, -1200, 1000));
    expect(entry.at.isBefore(fixture.seededAt), isTrue);
  });

  test('in the running Demo the settings put the rule in force, and those who hold the right are asked', () async {
    await withDemoSession((fixture, outbox, c) async {
      c
        ..listen(currentWorkspaceProvider, (_, _) {})
        ..listen(myMemberProvider, (_, _) {})
        ..listen(myPermissionsProvider, (_, _) {})
        ..listen(currentSettingsProvider, (_, _) {});
      await c.read(currentWorkspaceProvider.future);
      await c.read(myMemberProvider.future);
      await c.read(currentSettingsProvider.future);
      final second = c.read(tillSecondPersonPortProvider)! as DemoSecondPerson;
      expect(second.wanted(TillSecondPersonAction.refund, 5001), isTrue);
      expect(second.wanted(TillSecondPersonAction.refund, 5000), isFalse);
      final askable = await second.secondPersons('ws-1', TillSecondPersonAction.cashDifference);
      expect(askable.single.name, 'Chiara Rossi (PIN ${DemoSecondPerson.pin})');
      expect(await second.secondPersons('ws-1', TillSecondPersonAction.refund), isEmpty, reason: 'only the owner gives money back here');
      return null;
    });
  });

  test('the close the grocer decided alone says so in the day\'s report', () async {
    final drawer = DemoTillDrawer()..canSeeFinances = () => true;
    seedDemoShopClosedAlone(DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20, drawer: drawer, clock: () => DateTime.utc(2026, 12, 2, 10)));
    final close = (await drawer.dayCloses('ws')).single;
    final session = (await drawer.dayReport('ws', dayCloseId: close.id)).sessions.single;
    expect((session.differenceMinor, session.decidedAlone, session.approvedBy), (-1200, true, null));
  });
}
