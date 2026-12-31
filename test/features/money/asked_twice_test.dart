// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Somebody presses, the answer is lost, and they press again: a request for more half days and a recurring expense are
// each there once, also when the form was closed in between; the next one is a request of its own. What was sent without
// an answer is said as unknown, never as refused, and what stands is shown before anything more is sent. (A payout:
// pay_back_test.dart.)
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/expense_schedule_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/fake_event_repository.dart';
import '../../helpers/screens/money_screen.dart' show pumpMoney;
import '../../helpers/test_clock.dart' show kTestPeriod;

const _unanswered =
    'The answer did not arrive, so your request may already be recorded. '
    'Send it again as it is: it is recorded only once.';

/// The Demo's requests, each kept with its id; while [loses] the request is filed and its answer lost.
class _Events extends FakeEventRepository {
  final ids = <String>[];
  bool loses = false;
  Object? refuses;

  @override
  Future<String> requestQuotaExtension(
    String workspaceId, {
    required String requestId,
    required String period,
    required int halfDays,
  }) async {
    ids.add(requestId);
    if (refuses case final refusal?) {
      Error.throwWithStackTrace(refusal, StackTrace.current);
    }
    final id = await super.requestQuotaExtension(
      workspaceId,
      requestId: requestId,
      period: period,
      halfDays: halfDays,
    );
    if (loses) throw TimeoutException('the answer is lost');
    return id;
  }
}

/// The Demo's recurring expenses, each kept with its id; while [loses] it is set up and the answer lost.
class _Expenses extends DemoExpenses {
  _Expenses(super._m);

  final ids = <String>[];
  bool loses = false;

  @override
  Future<String> createExpenseSchedule(
    String workspaceId,
    ExpenseScheduleDraft draft, {
    required String requestId,
  }) async {
    ids.add(requestId);
    final id = await super.createExpenseSchedule(
      workspaceId,
      draft,
      requestId: requestId,
    );
    if (loses) throw TimeoutException('the answer is lost');
    return id;
  }
}

/// The Demo's money with those recurring expenses.
class _Money extends DemoMoney {
  late final _kept = _Expenses(this);

  @override
  _Expenses get expenses => _kept;
}

Finder _k(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_k(key));
  await tester.tap(_k(key));
  await tester.pumpAndSettle();
}

/// Leaves a form that was edited.
Future<void> _leave(WidgetTester tester) async {
  await _tap(tester, 'form-sheet-cancel');
  if (_k('unsaved-changes-discard').evaluate().isNotEmpty) {
    await _tap(tester, 'unsaved-changes-discard');
  }
}

void main() {
  group('more half days', () {
    late _Events events;

    setUp(() => events = _Events());

    /// Opens the form as a person does: `QuotaRequestForm.open`, behind the button of My finances.
    Future<void> open(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        _k('quota-request-button'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(tester, 'quota-request-button');
    }

    Future<void> ask(WidgetTester tester, String halfDays) async {
      await tester.enterText(_k('quota-request-count'), halfDays);
      await _tap(tester, 'money-submit-payment-2');
    }

    testWidgets(
      'a lost answer is sent again under its id, and the next request has its own',
      (tester) async {
        await pumpMoney(tester, events: events);
        await open(tester);
        events.loses = true;
        await ask(tester, '4');
        expect(find.text(_unanswered), findsOneWidget);
        expect(
          _k('quota-request-count'),
          findsOneWidget,
          reason: 'the form stays',
        );
        events.loses = false;
        await _tap(tester, 'money-submit-payment-2');
        expect(events.ids, [events.ids.first, events.ids.first]);
        expect(
          events.events.where((e) => e.type == EventType.quota),
          hasLength(1),
        );
        expect(
          find.text('Request sent — waiting for validation.'),
          findsOneWidget,
        );

        await open(tester);
        await ask(tester, '4');
        expect(events.ids.toSet(), hasLength(2));
        expect(
          events.events.where((e) => e.type == EventType.quota),
          hasLength(2),
        );
      },
    );

    testWidgets(
      'a form opened again goes on with the unanswered request, whatever is typed',
      (tester) async {
        await pumpMoney(tester, events: events);
        await open(tester);
        events.loses = true;
        await ask(tester, '4');
        await _leave(tester);
        events.loses = false;
        await open(tester);
        expect(find.text(_unanswered), findsOneWidget);
        expect(find.text('4'), findsOneWidget, reason: 'as it was sent');
        await _tap(tester, 'money-submit-payment-2');
        expect(events.ids.toSet(), hasLength(1));
        expect(events.events.single.payload['half_days'], 4);
      },
    );

    testWidgets(
      'what waits for a decision stands in the form before more is asked for',
      (tester) async {
        await events.requestQuotaExtension(
          'ws-1',
          requestId: 'yesterday',
          period: kTestPeriod,
          halfDays: 4,
        );
        await events.requestQuotaExtension(
          'ws-1',
          requestId: 'next-month',
          period: '2031-01',
          halfDays: 9,
        );
        await pumpMoney(tester, events: events);
        await open(tester);
        expect(
          find.textContaining(
            'You already asked for 4 extra half-days in this month',
          ),
          findsOneWidget,
        );
        expect(
          events.ids,
          hasLength(2),
          reason: 'nothing is sent by opening the form',
        );
        await _leave(tester);
      },
    );

    testWidgets(
      'a refusal says why and lets the number be changed; a number out of range is not sent',
      (tester) async {
        await pumpMoney(tester, events: events);
        await open(tester);
        await ask(tester, '0');
        expect(find.text('A whole number from 1 to 100.'), findsOneWidget);
        expect(events.ids, isEmpty);
        events.refuses = const PostgrestException(
          message: 'x',
          code: DkCode.dk409,
        );
        await ask(tester, '4');
        expect(find.text(_unanswered), findsNothing);
        expect(
          find.text(
            'This changed in the meantime. Reopen it to see where it stands.',
          ),
          findsOneWidget,
        );
        events.refuses = null;
        await ask(tester, '5');
        expect(events.ids.toSet(), hasLength(2));
        expect(events.events.single.payload['half_days'], 5);
      },
    );

    testWidgets(
      'a server that stopped undid the request: said so, and sent again under the same id',
      (tester) async {
        await pumpMoney(tester, events: events);
        await open(tester);
        events.refuses = const PostgrestException(
          message: 'statement timeout',
          code: PgCode.queryCanceled,
        );
        await ask(tester, '4');
        expect(
          find.text(
            'The server was too slow and stopped. Nothing was saved. Try again.',
          ),
          findsOneWidget,
        );
        events.refuses = null;
        await _tap(tester, 'money-submit-payment-2');
        expect(events.ids.toSet(), hasLength(1));
        expect(events.events, hasLength(1));
      },
    );
  });

  group('a recurring expense', () {
    late _Money money;
    late _Expenses expenses;

    setUp(() {
      money = _Money();
      expenses = money.expenses;
    });

    Future<void> openList(WidgetTester tester) async {
      await pumpMoney(tester, money: money);
      await tester.scrollUntilVisible(
        _k('scheduled-expenses-button'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(tester, 'scheduled-expenses-button');
    }

    Future<void> fill(
      WidgetTester tester, {
      String title = 'Internet',
      String amount = '39.99',
    }) async {
      await tester.enterText(_k('schedule-title'), title);
      await tester.enterText(_k('schedule-amount'), amount);
      await _tap(tester, 'schedule-submit');
    }

    testWidgets(
      'a lost answer: the form stays with what was typed and sends the same request again',
      (tester) async {
        await openList(tester);
        await _tap(tester, 'schedule-new');
        expenses.loses = true;
        await fill(tester);
        expect(find.text(_unanswered), findsOneWidget);
        expect(
          find.widgetWithText(TextField, 'Internet'),
          findsOneWidget,
          reason: 'what was typed is still there',
        );
        expenses.loses = false;
        await _tap(tester, 'schedule-submit');
        expect(expenses.ids, [expenses.ids.first, expenses.ids.first]);
        expect(money.expenseSchedules, hasLength(1));
        expect(
          find.text('Scheduled — waiting for the validators to confirm it.'),
          findsOneWidget,
        );

        await tester.pump(
          const Duration(seconds: 6),
        ); // the notice over the button goes
        await tester.pumpAndSettle();
        await _tap(tester, 'schedule-new');
        await fill(tester);
        expect(
          expenses.ids.toSet(),
          hasLength(2),
          reason: 'the next one is its own request',
        );
        expect(money.expenseSchedules, hasLength(2));
      },
    );

    testWidgets(
      'left without an answer: the list shows the one that stands, and typing it again adds none',
      (tester) async {
        await openList(tester);
        await _tap(tester, 'schedule-new');
        expenses.loses = true;
        await fill(tester);
        await tester.tap(_k('sheet-close').last); // the form's, over the list's
        await tester.pumpAndSettle();
        expect(_k('schedule-title'), findsNothing);
        expect(
          find.text('Internet'),
          findsOneWidget,
          reason: 'the agreement that waits stands in the list',
        );
        expenses.loses = false;
        await _tap(tester, 'schedule-new');
        await fill(tester);
        expect(expenses.ids.toSet(), hasLength(1));
        expect(money.expenseSchedules, hasLength(1));
      },
    );

    testWidgets('other entries are another request', (tester) async {
      await openList(tester);
      await _tap(tester, 'schedule-new');
      expenses.loses = true;
      await fill(tester);
      expenses.loses = false;
      await fill(tester, amount: '45');
      expect(expenses.ids.toSet(), hasLength(2));
      expect(
        [for (final s in money.expenseSchedules) s.amountCents],
        [3999, 4500],
      );
    });
  });
}
