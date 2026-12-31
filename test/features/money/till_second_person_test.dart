// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A second person at the till: a refund, a payment of an invoice taken back and a close with a cash difference that the
// server refuses until someone who holds the right types their PIN. The same request goes again with the approval;
// cancelled, the form stays with all that was entered; a wrong PIN and a lockout are said in words; the dialog fits a
// phone at twice the text size; a till that cannot ask says what the server said. Who agreed, or that it was decided
// alone, stands on the close, in the day's report and in the audit trail.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/audit_trail.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/till_day.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_invoice_payment.dart';
import 'package:deskilo/features/money/domain/till_second_person.dart';
import 'package:deskilo/features/money/presentation/counter_receipts_screen.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_drawer_screen.dart';
import 'package:deskilo/features/money/presentation/till_pin_dialog.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/counter_hanging_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_invoice_payment_providers.dart';
import 'package:deskilo/features/money/providers/till_second_person_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/no_hanging_sales.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _phone = Size(390, 844);
const _wide = Size(1440, 900);

/// The server's refusal of an act that wants a second person, for [action].
PostgrestException _wanted(String action) => PostgrestException(
  message: 'a second person approves this',
  code: DkCode.dkl24,
  details: '{"action": "$action", "reason": "second_person"}',
);

/// The second persons of the business: Sam with the PIN 4821, whose approvals lock after two wrong ones.
class _Second implements TillSecondPersonPort {
  _Second({this.nobody = false});

  final bool nobody;
  final asked = <TillSecondPersonAsk>[];
  var _wrong = 0;

  @override
  Future<List<TillApprover>> secondPersons(String workspaceId, TillSecondPersonAction action) async =>
      nobody ? const [] : const [TillApprover(memberId: 'm-sam', name: 'Sam Supervisor')];

  @override
  Future<TillApproval> approveSecond(String workspaceId, TillSecondPersonAsk ask, {required String approverMemberId, required String pin}) async {
    asked.add(ask);
    if (_wrong >= 2) return const TillApprovalRefused(TillApprovalRefusal.locked);
    if (pin == '4821') return const TillApproved('approval-1');
    _wrong++;
    return const TillApprovalRefused(TillApprovalRefusal.wrongPin);
  }

  @override
  Future<List<TillDecidedAlone>> decidedAlone(String workspaceId, {required DateTime from, required DateTime until}) async => const [];
}

CounterBookReceipt _receipt(String id, String kind, {String? corrects}) => CounterBookReceipt(
  id: id,
  kind: kind,
  state: 'finalized',
  currency: 'EUR',
  totalMinor: 4000,
  taxMinor: 0,
  revision: 1,
  lines: const [],
  tenders: const [CounterBookTender(id: 't', part: 1, kind: 'cash', amountMinor: 4000, state: 'accepted')],
  number: 'T-$id',
  finalizedAt: DateTime.utc(2026, 12, 13, 10),
  correctsId: corrects,
);

/// The till's book, whose refund wants a second person: what was sent, as its request id and its approval.
class _Book extends DemoTill implements CounterBookPort {
  _Book() : super(country: 'ES', currency: 'EUR', vatPercent: 21);

  final sent = <(String, String?)>[];

  @override
  Future<CounterBook> book(String workspaceId) async =>
      CounterBook([_receipt('sale', 'sale'), _receipt('corr', 'correction', corrects: 'sale'), _receipt('pay', 'payment')]);

  @override
  Future<void> refund(String workspaceId, {required String requestId, required String correctionId, required List<CounterRefundPart> parts, String? approvalId}) async {
    sent.add((requestId, approvalId));
    if (approvalId == null) throw _wanted('refund');
  }
}

/// The payments of an invoice at the till, whose reversal wants a second person.
class _Reverser implements TillInvoicePaymentPort {
  final sent = <(String, String?)>[];

  @override
  Future<TillInvoicePaid> pay(String workspaceId,
          {required String requestId, required String? sessionId, required String invoiceId, required int amountMinor, required TillInvoiceTender tender}) =>
      throw UnimplementedError();

  @override
  Future<TillInvoicePaid> reverse(String workspaceId, {required String requestId, required String? sessionId, required String receiptId, String? approvalId}) async {
    sent.add((requestId, approvalId));
    if (approvalId == null) throw _wanted('refund');
    return const TillInvoicePaid(receiptId: 'rev', number: 'T-0009', dueAfterMinor: 4000);
  }
}

/// A drawer whose close with a difference wants a second person; [alone] stands for the only holder of the right, whose
/// close goes through and says so.
class _Drawer extends DemoTillDrawer {
  _Drawer({this.alone = false});

  final bool alone;
  final sent = <(String, String?)>[];

  @override
  Future<DrawerClosed> closeSession(String workspaceId, {required String requestId, required String sessionId, required DrawerCount count, String? approvalId}) async {
    sent.add((requestId, approvalId));
    if (approvalId == null && !alone) throw _wanted('cash_difference');
    return DrawerClosed(
      sessionId: sessionId,
      expectedMinor: 5000,
      countedMinor: count.countedMinor,
      differenceMinor: count.countedMinor - 5000,
      bankedMinor: 0,
      unresolvedCardMinor: 0,
      approvedBy: alone ? null : 'Sam Supervisor',
      decidedAlone: alone,
    );
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await _settle(tester);
}

/// Sam types [pin] in the open dialog and approves.
Future<void> _approve(WidgetTester tester, String pin) async {
  await _tap(tester, 'till-second-person-approver-m-sam');
  await tester.enterText(_key('till-second-person-pin'), pin);
  await _tap(tester, 'till-second-person-approve');
}

/// The receipts of the till, with [second] to ask.
Future<({_Book book, _Reverser reverser})> _receipts(WidgetTester tester, TillSecondPersonPort? second, {Size size = _wide}) async {
  final x = (book: _Book(), reverser: _Reverser());
  await pumpApp(
    tester,
    const CounterReceiptsScreen(workspaceId: 'ws-1'),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      counterBookPortProvider.overrideWithValue(x.book),
      counterHangingPortProvider.overrideWithValue(const NoHangingSales()),
      tillInvoicePaymentPortProvider.overrideWithValue(x.reverser),
      tillSecondPersonPortProvider.overrideWithValue(second),
    ],
  );
  await _settle(tester);
  return x;
}

/// The refund of [amount] typed and sent.
Future<void> _refund(WidgetTester tester, String amount) async {
  await _tap(tester, 'counter-refund-corr');
  await tester.enterText(_key('counter-refund-amount'), amount);
  await _tap(tester, 'counter-refund-submit');
}

/// The till with a float of 50.00, counted 40.00 and closed.
Future<_Drawer> _close(WidgetTester tester, TillSecondPersonPort second, {bool alone = false}) async {
  final drawer = _Drawer(alone: alone)..canSeeFinances = () => true;
  await drawer.openSession('ws-1', requestId: 'seed', tillId: 'demo-till-front', floatMinor: 5000);
  await pumpApp(
    tester,
    const TillDrawerScreen(workspaceId: 'ws-1', currency: 'EUR', canManage: true),
    size: _wide,
    overrides: [
      tillDrawerPortProvider.overrideWithValue(drawer),
      drawerSettingsProvider.overrideWith((ref) => const DrawerSettings(blindCount: false, byDenomination: false, paidOutLimitMinor: 0)),
      tillSecondPersonPortProvider.overrideWithValue(second),
    ],
  );
  await _settle(tester);
  await _tap(tester, 'drawer-close-demo-till-front');
  await tester.enterText(_key('drawer-counted'), '40');
  await tester.pump();
  await _tap(tester, 'drawer-close-reason-counting_error');
  await _tap(tester, 'drawer-close-submit');
  return drawer;
}

void main() {
  testWidgets('a refund the business wants approved: the PIN of a second person, and the same request again', (tester) async {
    final second = _Second();
    final x = await _receipts(tester, second);
    await _refund(tester, '25');
    expect(_key('till-second-person-approval'), findsOneWidget);
    expect(find.text(_en.tillSecondPersonRefundTitle('€25.00')), findsOneWidget);
    await _approve(tester, '4821');
    expect(x.book.sent.length, 2);
    expect(x.book.sent.first.$2, isNull);
    expect(x.book.sent.last, (x.book.sent.first.$1, 'approval-1'), reason: 'the same request, now with the approval');
    final ask = second.asked.single;
    expect((ask.requestId, ask.action, ask.subjectId, ask.amountMinor), (x.book.sent.first.$1, TillSecondPersonAction.refund, 'corr', 2500));
    expect(find.text(_en.counterSaleRefundDone), findsOneWidget);
    expect(_key('counter-refund-amount'), findsNothing);
  });

  testWidgets('cancelled, the refund stays open with the amount typed and says what is missing', (tester) async {
    final x = await _receipts(tester, _Second());
    await _refund(tester, '25');
    await _tap(tester, 'till-second-person-cancel');
    expect(_key('till-second-person-approval'), findsNothing);
    expect(tester.widget<EditableText>(find.descendant(of: _key('counter-refund-amount'), matching: find.byType(EditableText))).controller.text, '25');
    expect(find.text(_en.refusalCounterSecondPerson), findsOneWidget);
    await _tap(tester, 'counter-refund-submit');
    await _approve(tester, '4821');
    expect({for (final (id, _) in x.book.sent) id}.length, 1, reason: 'asked again, it is still the same request');
    expect(_key('counter-refund-amount'), findsNothing);
  });

  testWidgets('a wrong PIN and a lockout are said in the dialog, and nothing is refunded', (tester) async {
    final x = await _receipts(tester, _Second());
    await _refund(tester, '25');
    await _approve(tester, '1111');
    expect(find.text(_en.tillSecondPersonWrongPin), findsOneWidget);
    await _approve(tester, '1111');
    await _approve(tester, '4821');
    expect(find.text(_en.tillSecondPersonLocked), findsOneWidget);
    expect(x.book.sent.length, 1);
  });

  testWidgets('with nobody to ask the dialog says so', (tester) async {
    await _receipts(tester, _Second(nobody: true));
    await _refund(tester, '25');
    expect(find.text(_en.tillSecondPersonNobody), findsOneWidget);
  });

  testWidgets('the shared dialog names what it is told and answers with the approval alone', (tester) async {
    final typed = <String>[];
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showTillPinDialog(
              context,
              TillPinAsk(
                name: 'till-second-person',
                title: 'What is approved',
                who: 'Who',
                nobody: 'Nobody',
                approvers: () async => const [TillApprover(memberId: 'm-sam', name: 'Sam')],
                approve: (who, pin) async {
                  typed.add('${who.memberId} $pin');
                  return null;
                },
              ),
            ),
            child: const Text('Ask'),
          ),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await tester.tap(find.text('Ask'));
    await _settle(tester);
    expect(find.text('What is approved'), findsOneWidget);
    expect(_key('till-second-person-why'), findsNothing);
    await _approve(tester, '1234');
    expect(typed, ['m-sam 1234']);
    expect(_key('till-second-person-approval'), findsNothing);
  });

  testWidgets('a till without the port keeps the refund and names the refusal', (tester) async {
    await _receipts(tester, null);
    await _refund(tester, '25');
    expect(_key('till-second-person-approval'), findsNothing);
    expect(find.text(_en.refusalCounterSecondPerson), findsOneWidget);
  });

  testWidgets('on a phone at twice the text size the refund is approved', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final x = await _receipts(tester, _Second(), size: _phone);
    // a phone at this text size shows a few receipts at once
    final list = find.descendant(of: _key('counter-receipts'), matching: find.byType(ListView));
    await tester.scrollUntilVisible(_key('counter-refund-corr'), 200, scrollable: find.descendant(of: list, matching: find.byType(Scrollable)).first);
    await _refund(tester, '25');
    expect(tester.takeException(), isNull);
    for (final key in ['till-second-person-cancel', 'till-second-person-approve']) {
      expect(tester.getSize(_key(key)).height, greaterThanOrEqualTo(48));
    }
    await _approve(tester, '4821');
    expect(tester.takeException(), isNull);
    expect(x.book.sent.last.$2, 'approval-1');
  });

  testWidgets('a payment of an invoice taken back asks the same way', (tester) async {
    final second = _Second();
    final x = await _receipts(tester, second);
    await _tap(tester, 'counter-reverse-pay');
    await _tap(tester, 'counter-reverse-confirm');
    await _approve(tester, '4821');
    expect(x.reverser.sent.last, (x.reverser.sent.first.$1, 'approval-1'));
    expect((second.asked.single.subjectId, second.asked.single.amountMinor), ('pay', 4000));
    expect(find.text(_en.counterPaymentReversed('T-0009')), findsOneWidget);
  });

  testWidgets('a close with a difference: approved by a second person, who is named on it', (tester) async {
    final second = _Second();
    final drawer = await _close(tester, second);
    expect(find.text(_en.tillSecondPersonDifferenceTitle), findsOneWidget);
    await _approve(tester, '4821');
    expect(drawer.sent.last, (drawer.sent.first.$1, 'approval-1'));
    final ask = second.asked.single;
    expect((ask.action, ask.subjectId, ask.amountMinor), (TillSecondPersonAction.cashDifference, 'demo-session-1', 4000));
    expect(find.text(_en.tillSecondPersonApprovedBy('Sam Supervisor')), findsOneWidget);
  });

  testWidgets('cancelled, the close stays open with the count and its reason', (tester) async {
    await _close(tester, _Second());
    await _tap(tester, 'till-second-person-cancel');
    expect(_key('drawer-closed-counts'), findsNothing);
    expect(tester.widget<EditableText>(find.descendant(of: _key('drawer-counted'), matching: find.byType(EditableText))).controller.text, '40');
    expect(find.text(_en.refusalCounterSecondPerson), findsOneWidget);
  });

  testWidgets('the only holder closes without a second person, and the close says it was decided alone', (tester) async {
    final drawer = await _close(tester, _Second(), alone: true);
    expect(drawer.sent.length, 1);
    expect(find.text(_en.tillSecondPersonAlone), findsOneWidget);
  });

  test('the answer of a close and the day\'s report read who agreed; without the key nobody was asked', () {
    const figures = {'expected_minor': '1', 'counted_minor': '1', 'difference_minor': '0', 'banked_minor': '0', 'unresolved_card_minor': '0'};
    final closed = DrawerClosed.fromJson(const {...figures, 'session_id': 's', 'approved_by': 'Sam'});
    expect((closed.approvedBy, closed.decidedAlone), ('Sam', false));
    expect(DrawerClosed.fromJson(const {...figures, 'session_id': 's', 'decided_alone': true}).decidedAlone, isTrue);
    final day = DaySession.fromJson(const {...figures, 'till': 'Front', 'float_minor': '1', 'decided_alone': true});
    expect((day.approvedBy, day.decidedAlone), (null, true));
    expect(DaySession.fromJson(const {...figures, 'till': 'Front', 'float_minor': '1'}).decidedAlone, isFalse);
  });

  test('the audit trail names what was decided alone: who, how much and above which limit', () {
    TillDecidedAlone? entry(Map<String, Object?> payload) =>
        TillDecidedAlone.of(payload, at: DateTime(2026, 5, 4, 18), memberId: 'm-1');
    final refund = entry(const {'what': 'till_refund', 'amount_cents': 6000, 'currency': 'EUR', 'reference': 'T-0012', 'limit_cents': 5000})!;
    final short = entry(const {'what': 'cash_difference', 'amount_cents': -700, 'currency': 'EUR', 'reference': 'Front'})!;
    expect(entry(const {'what': 'bill_paid', 'amount_cents': 6000}), isNull, reason: 'another decision taken alone is not the till\'s');
    final trail = buildAuditEvents(
      invoices: const [], matches: const {}, timezone: 'Europe/Paris',
      acts: (exports: const [], decidedAlone: [refund, short], memberNames: const {'m-1': 'Olive Owner'}),
    );
    expect([for (final e in trail) e.amountCents], [-6000, -700]);
    expect({for (final e in trail) (e.kind, e.actor)}, {('decided_alone', 'Olive Owner')});
    expect(trail.first.description, contains('50.00'));
    expect(trail.first.reference, 'T-0012');
    expect(trail.last.description, 'Cash difference without a second person');
  });
}
