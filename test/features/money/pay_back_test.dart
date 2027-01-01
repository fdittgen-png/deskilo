// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Paying a credit note back from its page, against the Demo's own rules: whole,
// in parts and as credit, what waits for a second person, and one request for
// one intent whatever happens to the answer or to the page beneath.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/application/invoice_action.dart';
import 'package:deskilo/features/money/domain/invoice_action_commands.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page_bar.dart';
import 'package:deskilo/features/money/presentation/invoicing/pay_back_sheet.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/recorded_payments_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/fake_event_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/invoices.dart' show seededMoney;
import '../../helpers/test_session.dart';

/// The Demo's commands, counted: what was sent under which request, an answer
/// held back, one that gets lost and a refusal.
class _Commands implements InvoiceActionCommands {
  _Commands(DemoMoney money) : _demo = FakeInvoiceActionCommands(money);

  final FakeInvoiceActionCommands _demo;
  final sent = <({String request, int? cents, DateTime? day, RefundWay? way, String note})>[];
  Completer<void>? heldBack;
  bool loseAnswer = false;

  /// While true the payout is made and only its answer gets lost.
  bool loseAfter = false;
  Object? refuseWith;

  @override
  Future<void> settleCreditInvoice(
    String invoiceId, {
    required String requestId,
    String note = '',
    int? amountCents,
    DateTime? day,
    RefundWay? way,
  }) async {
    sent.add((request: requestId, cents: amountCents, day: day, way: way, note: note));
    if (heldBack case final wait?) await wait.future;
    if (loseAnswer) throw const JsonShapeException('rpc', 'pending', 'bool', 'null');
    if (refuseWith case final refusal?) Error.throwWithStackTrace(refusal, StackTrace.current);
    await _demo.settleCreditInvoice(
      invoiceId,
      requestId: requestId,
      note: note,
      amountCents: amountCents,
      day: day,
      way: way,
    );
    if (loseAfter) throw TimeoutException('the answer is lost');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Finder _k(String key) => find.byKey(ValueKey(key));

/// A few frames, for a screen with a mark that keeps turning.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Presses the control under [key], brought into sight first.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_k(key));
  await tester.tap(_k(key));
  await tester.pumpAndSettle();
}

Future<void> _amount(WidgetTester tester, String text) async {
  await tester.enterText(_k('pay-back-amount'), text);
  await tester.pump();
}

/// Chooses the way [wire] from the list.
Future<void> _way(WidgetTester tester, String wire) async {
  await _tap(tester, 'pay-back-way-$wire');
}

Future<void> _submit(WidgetTester tester) => _tap(tester, 'pay-back-submit');

/// Sends while the answer gets lost, and leaves the dialog that looks for it.
Future<void> _submitLost(WidgetTester tester) async {
  await tester.ensureVisible(_k('pay-back-submit'));
  await tester.tap(_k('pay-back-submit'));
  await _frames(tester);
  await _tap(tester, 'invoice-action-unknown-close');
}

/// Leaves the edited form: Cancel, and yes to the question about its entries.
Future<void> _leave(WidgetTester tester) async {
  await _tap(tester, 'form-sheet-cancel');
  await _tap(tester, 'unsaved-changes-discard');
  expect(_k('pay-back-amount'), findsNothing, reason: 'the form is closed');
}

/// Every text on screen shows all of its words.
void _expectUncut(WidgetTester tester) {
  for (final e in find.byType(RichText).evaluate()) {
    final box = e.renderObject;
    if (box is RenderParagraph) {
      expect(box.didExceedMaxLines, isFalse, reason: box.text.toPlainText());
    }
  }
}

void main() {
  late DemoMoney money;
  late _Commands commands;
  late Invoice note;
  late FakeEventRepository events;
  late TestSession session;

  setUp(() async {
    events = FakeEventRepository();
    session = TestSession();
    money = await seededMoney(matched: false, events: events);
    note = money.invoices.single.copyWith(
      id: 'note',
      totalCents: -17760,
      issuedAt: money.clock().subtract(const Duration(days: 3)),
    );
    money.invoices
      ..clear()
      ..add(note);
    commands = _Commands(money);
  });

  /// The page of the credit note. Another shell holds it from 1000 px on, as in
  /// the app: a window that crosses it builds the page anew.
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 1600),
    String language = 'en',
    List<Override> overrides = const [],
  }) async {
    await pumpApp(
      tester,
      LayoutBuilder(
        builder: (context, room) => KeyedSubtree(
          key: ValueKey(room.maxWidth >= 1000),
          child: const InvoicePage(invoiceId: 'note'),
        ),
      ),
      size: size,
      locale: Locale(language),
      overrides: [
        ...standardTestOverrides(money: money, events: events),
        invoiceReceiptActionsProvider.overrideWithValue(
          InvoiceReceiptActions(commands, money.invoiceQueries),
        ),
        session.override,
        ...overrides,
      ],
    );
    session.follow(ProviderScope.containerOf(tester.element(find.byType(InvoicePage))));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) => _tap(tester, 'invoice-page-refund');

  int due() => creditNoteRefundDueCents(note, all: money.invoices, matches: money.invoiceMatchesStore);
  DateTime day(int ago) {
    final d = money.clock().subtract(Duration(days: ago));
    return DateTime(d.year, d.month, d.day);
  }

  /// Turns the window to [size]; the page under the open form is replaced.
  Future<void> turn(WidgetTester tester, Size size) async {
    final page = tester.element(find.byType(InvoicePage, skipOffstage: false));
    tester.view.physicalSize = size * tester.view.devicePixelRatio;
    await _frames(tester);
    expect(page.mounted, isFalse, reason: 'the page beneath was built anew');
  }

  testWidgets('the page is titled credit note, never invoice; on a phone the number alone is read', (tester) async {
    await pump(tester, size: const Size(1440, 1200));
    expect(find.text('Credit note ${note.number}'), findsOneWidget);
    expect(find.text('Invoice ${note.number}'), findsNothing);
    await turn(tester, const Size(390, 1600));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Credit note ${note.number}'), findsOneWidget);
  });

  testWidgets('whole: the form proposes all that is due, today, by transfer', (tester) async {
    await pump(tester);
    await open(tester);
    expect(find.text('The business owes the customer €177.60 on this credit note.'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is HelpDot && w.anchor == MoneyHelpAnchor.moneyPayBack), findsOneWidget);
    expect(find.text('After this, nothing is left to pay back.'), findsOneWidget);
    await _submit(tester);
    final sent = commands.sent.single;
    expect((sent.cents, sent.day, sent.way), (17760, day(0), RefundWay.transfer));
    expect(find.text('Paid back: €177.60'), findsOneWidget);
    expect(due(), 0);
    expect(_k('invoice-page-refund'), findsNothing);
    expect(find.textContaining('€177.60 paid back · '), findsOneWidget);
    expect(find.textContaining('Bank transfer'), findsOneWidget);
  });

  testWidgets('a part, then the rest kept as credit: the refund stays open until all is given back', (tester) async {
    await pump(tester);
    await open(tester);
    await _amount(tester, '100');
    expect(find.text('After this, €77.60 is still to be paid back.'), findsOneWidget);
    await _submit(tester);
    expect(find.text('Paid back: €100.00'), findsOneWidget);
    expect(find.text('€77.60 to pay back'), findsOneWidget);
    await open(tester);
    await _way(tester, 'credit');
    expect(find.textContaining('No money goes out.'), findsOneWidget);
    expect(find.descendant(of: _k('pay-back-submit'), matching: find.text('Keep as credit')), findsOneWidget);
    await _submit(tester);
    expect([for (final s in commands.sent) (s.cents, s.way)], [
      (10000, RefundWay.transfer),
      (7760, RefundWay.credit),
    ]);
    expect(commands.sent.map((s) => s.request).toSet(), hasLength(2));
    expect(due(), 0);
    expect(find.textContaining('€77.60 kept as credit · '), findsOneWidget);
    expect(_k('invoice-page-refund'), findsNothing);
  });

  testWidgets('empty, zero and more than is due are said under the amount, and nothing is sent', (tester) async {
    await pump(tester);
    await open(tester);
    for (final (text, words) in [
      ('', 'Enter an amount above zero.'),
      ('0', 'Enter an amount above zero.'),
      ('177.61', 'At most €177.60 can be paid back.'),
    ]) {
      await _amount(tester, text);
      await _submit(tester);
      expect(find.descendant(of: _k('pay-back-amount'), matching: find.text(words)), findsOneWidget, reason: text);
    }
    expect(commands.sent, isEmpty);
  });

  testWidgets('a day in the future or before the credit note is said under the day, and nothing is sent', (tester) async {
    await pump(tester);
    await open(tester);
    for (final ago in [-1, 4]) {
      final d = day(ago);
      await tester.enterText(
        find.descendant(of: _k('pay-back-day'), matching: find.byType(EditableText)),
        '${d.month}/${d.day}/${d.year}',
      );
      await _submit(tester);
      expect(
        find.descendant(of: _k('pay-back-day'), matching: find.textContaining('Choose a day from')),
        findsOneWidget,
        reason: '$ago days ago',
      );
    }
    expect(commands.sent, isEmpty);
  });

  for (final way in const ['cash', 'transfer', 'card', 'other', 'credit']) {
    testWidgets('the way $way is sent as chosen, with the note', (tester) async {
      await pump(tester);
      await open(tester);
      await _way(tester, way);
      await tester.enterText(_k('pay-back-note'), 'as agreed');
      await _submit(tester);
      expect((commands.sent.single.way!.wire, commands.sent.single.note), (way, 'as agreed'));
      expect(money.creditNoteRefundsStore['note']!.single.way!.wire, way);
    });
  }

  testWidgets('under a rule for refunds the payout waits, is told, and no second one is offered', (tester) async {
    money.refundPolicyConfigured = true;
    await pump(tester);
    await open(tester);
    await _amount(tester, '100');
    await _submit(tester);
    expect(find.text('This payout waits for a second person. It counts once it is approved.'), findsOneWidget);
    expect(find.textContaining('€100.00 to pay back, waiting for a second approval'), findsOneWidget);
    expect(find.text('€177.60 to pay back'), findsOneWidget);
    expect(_k('invoice-page-refund'), findsNothing);
    expect(money.creditNoteRefundsStore, isEmpty);
  });

  testWidgets('under a rule for payments the recorded part waits, and is not said to be kept yet', (tester) async {
    money.matchPolicyConfigured = true;
    await pump(tester);
    await open(tester);
    await _way(tester, 'credit');
    await _submit(tester);
    expect(find.text('This payout waits for a second person. It counts once it is approved.'), findsOneWidget);
    expect(find.textContaining('Kept as credit:'), findsNothing);
    expect(find.textContaining('€177.60 to keep as credit, waiting for a second approval'), findsOneWidget);
    expect(_k('invoice-page-refund'), findsNothing);
  });

  testWidgets('parts that cannot be read are said, and nothing is offered on a guess', (tester) async {
    await pump(
      tester,
      overrides: [creditNoteRefundsProvider.overrideWith((ref) async => throw StateError('parts'))],
    );
    expect(_k('invoice-story-refunds-unread-note'), findsOneWidget);
    expect(_k('invoice-story-refunds-retry-note'), findsOneWidget);
    expect(_k('invoice-page-refund'), findsNothing);
  });

  testWidgets('a refusal is said in the open form, and the corrected entries are a new request', (tester) async {
    await pump(tester);
    await open(tester);
    commands.refuseWith = const PostgrestException(message: 'x', code: DkCode.dk409);
    await _submit(tester);
    expect(find.text('This is more than is left to pay back. Check the amount again.'), findsOneWidget);
    commands.refuseWith = null;
    await _amount(tester, '50');
    await _submit(tester);
    expect(commands.sent.map((s) => s.request).toSet(), hasLength(2));
    expect(find.text('Paid back: €50.00'), findsOneWidget);
  });

  testWidgets('a lost answer is sent again under its request, also from a form that was closed', (tester) async {
    await pump(tester);
    await open(tester);
    await _amount(tester, '100');
    commands.loseAnswer = true;
    await _submitLost(tester);
    await _submitLost(tester);
    await _leave(tester);
    await open(tester);
    // The entries rest as they were sent.
    await tester.tap(_k('pay-back-amount'), warnIfMissed: false);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
    commands.loseAnswer = false;
    await _submit(tester);
    expect(commands.sent, hasLength(3));
    expect(commands.sent.toSet(), hasLength(1), reason: 'the same request and entries');
    expect(find.text('Paid back: €100.00'), findsOneWidget);
    expect(due(), 7760);
  });

  testWidgets('a payout that was made and not answered is made once: sent again under its request, and the next one of '
      'the same amount under its own', (tester) async {
    await pump(tester);
    await open(tester);
    await _amount(tester, '30');
    commands.loseAfter = true;
    await _submitLost(tester);
    expect(due(), 14760, reason: 'the server made it');
    commands.loseAfter = false;
    await _submit(tester);
    expect(commands.sent.map((s) => s.request).toSet(), hasLength(1));
    expect(due(), 14760);
    expect(find.text('Paid back: €30.00'), findsOneWidget);

    await open(tester);
    await _amount(tester, '30');
    await _submit(tester);
    expect(commands.sent.map((s) => s.request).toSet(), hasLength(2));
    expect(due(), 11760);
  });

  testWidgets('an app started again after a payout whose answer was lost: what is left is shown before anything is sent', (
    tester,
  ) async {
    await pump(tester);
    await open(tester);
    await _amount(tester, '30');
    commands.loseAfter = true;
    await _submitLost(tester);
    commands.loseAfter = false;
    await tester.pumpWidget(const SizedBox());
    await pump(tester);
    await open(tester);
    expect(find.text('The business owes the customer €147.60 on this credit note.'), findsOneWidget);
    expect(commands.sent, hasLength(1), reason: 'nothing is sent by opening the form');
  });

  testWidgets('an unanswered payout belongs to the account that sent it: another account starts anew', (tester) async {
    await pump(tester);
    await open(tester);
    await _amount(tester, '100');
    commands.loseAnswer = true;
    await _submitLost(tester);
    await _leave(tester);
    session.signIn('user-2');
    await tester.pumpAndSettle();
    commands.loseAnswer = false;
    await open(tester);
    expect(
      tester
          .widget<EditableText>(find.descendant(of: _k('pay-back-amount'), matching: find.byType(EditableText)))
          .controller
          .text,
      '177.60',
    );
    await _submit(tester);
    expect([for (final s in commands.sent) s.cents], [10000, 17760]);
    expect(commands.sent.map((s) => s.request).toSet(), hasLength(2));
  });

  testWidgets('the session read again for the same account keeps the unanswered payout', (tester) async {
    await pump(tester);
    await open(tester);
    await _amount(tester, '100');
    commands.loseAnswer = true;
    await _submitLost(tester);
    await _leave(tester);
    ProviderScope.containerOf(tester.element(find.byType(InvoicePage))).invalidate(authStateProvider);
    await tester.pumpAndSettle();
    commands.loseAnswer = false;
    await open(tester);
    await _submit(tester);
    expect(commands.sent, hasLength(2));
    expect(commands.sent.toSet(), hasLength(1), reason: 'the same request and entries');
  });

  testWidgets('another account signed in under the open form: nothing is sent, and it is said', (tester) async {
    await pump(tester);
    await open(tester);
    session.signIn('user-2');
    await tester.pumpAndSettle();
    await _submit(tester);
    expect(commands.sent, isEmpty);
    expect(find.textContaining('Nothing was sent: the account that opened this form'), findsOneWidget);
  });

  testWidgets('every entrance: a payout that waits is said, and no form opens for a second one', (tester) async {
    money.refundPolicyConfigured = true;
    await pump(tester);
    await open(tester);
    await _amount(tester, '100');
    await _submit(tester);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    final entrance = tester.element(find.byType(InvoicePageBar));
    expect(await payBackCreditNote(entrance, entrance as WidgetRef, note), isFalse);
    await tester.pumpAndSettle();
    expect(_k('pay-back-amount'), findsNothing);
    expect(find.text('This payout waits for a second person. It counts once it is approved.'), findsOneWidget);
    expect(commands.sent, hasLength(1));
  });

  testWidgets('a second tap and going back while the answer is outstanding: one command', (tester) async {
    await pump(tester);
    await open(tester);
    commands.heldBack = Completer<void>();
    await tester.ensureVisible(_k('pay-back-submit'));
    await tester.tap(_k('pay-back-submit'));
    await tester.tap(_k('pay-back-submit'), warnIfMissed: false);
    await _frames(tester);
    await tester.tap(_k('pay-back-submit'), warnIfMissed: false);
    await tester.tap(_k('form-sheet-cancel'), warnIfMissed: false);
    await tester.binding.handlePopRoute();
    await tester.tapAt(const Offset(10, 10));
    await _frames(tester);
    expect(_k('pay-back-amount'), findsOneWidget);
    commands.heldBack!.complete();
    await tester.pumpAndSettle();
    expect(commands.sent, hasLength(1));
    expect(find.text('Paid back: €177.60'), findsOneWidget);
    expect(_k('pay-back-amount'), findsNothing);
  });

  testWidgets('the window changes size with the form open: one command with what was typed', (tester) async {
    await pump(tester, size: const Size(800, 1280));
    await open(tester);
    await _amount(tester, '12.34');
    await _way(tester, 'cash');
    await turn(tester, const Size(1280, 900));
    await _submit(tester);
    final sent = commands.sent.single;
    expect((sent.cents, sent.way), (1234, RefundWay.cash));
    expect(find.text('Paid back: €12.34'), findsOneWidget);
  });

  testWidgets('177.60 in the Demo: 100.00 by transfer, 77.60 kept, the next invoice paid from it', (tester) async {
    final next = note.copyWith(id: 'next', totalCents: 5000);
    money.invoices.add(next);
    await pump(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(InvoicePage)));
    final now = money.clock();
    final month = (
      workspaceId: note.workspaceId,
      from: DateTime(now.year, now.month),
      to: DateTime(now.year, now.month + 1),
    );
    // What the month received and what it invoiced.
    Future<(int, int)> figures() async {
      container.invalidate(receivedPaymentsProvider(month));
      final keep = container.listen(receivedPaymentsProvider(month), (_, _) {});
      final received = await container.read(receivedPaymentsProvider(month).future);
      keep.close();
      return (
        received.fold(0, (sum, p) => sum + p.minor),
        money.invoices.fold(0, (sum, i) => sum + i.totalCents),
      );
    }

    final before = await figures();
    await open(tester);
    await _amount(tester, '100');
    await _submit(tester);
    await open(tester);
    await _way(tester, 'credit');
    await _submit(tester);
    expect((due(), money.ledger.last.kind), (0, LedgerKind.credit));
    await money.invoiceCommands.matchInvoice(
      invoiceId: next.id,
      paymentLedgerId: money.ledger.last.id,
      resolution: MatchResolution.overCreditNote,
    );
    expect(
      invoiceBalanceOf(
        next,
        money.invoiceMatchesStore[next.id],
        all: money.invoices,
        matches: money.invoiceMatchesStore,
      ).remainingCents,
      0,
    );
    expect(await figures(), before);
  });

  for (final language in const ['en', 'de', 'fr', 'es', 'it']) {
    for (final width in const [390.0, 768.0, 1440.0]) {
      testWidgets('no label is cut at ${width.toInt()} px in $language', (tester) async {
        await pump(tester, size: Size(width, 1200), language: language);
        await open(tester);
        _expectUncut(tester);
        await _way(tester, 'credit');
        _expectUncut(tester);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
