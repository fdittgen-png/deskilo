// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Somebody presses, the answer is lost, and they press again: a request for more half days and a recurring expense are
// each there once, also when the form was closed in between; the next one is a request of its own. What was sent without
// an answer is said as unknown, never as refused, and what stands is shown before anything more is sent. Asked again,
// the form says what became of the request meanwhile: it waits, was approved, or no longer stands, and only then is the
// next press a new one. (A payout: pay_back_test.dart.)
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/expense_schedule_draft.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/fake_event_repository.dart';
import '../../helpers/mock_providers.dart' show FakeWorkspaceRepository;
import '../../helpers/screens/money_screen.dart' show pumpMoney;
import '../../helpers/test_clock.dart' show kTestPeriod;

const _unanswered =
    'The answer did not arrive, so your request may already be recorded. '
    'Send it again as it is: it is recorded only once.';

const _approved = 'Your request had arrived and is already approved.';

const _gone =
    'Your request had arrived and no longer stands: it was declined or has ended. '
    'Sending it again makes a new request.';

const _unread =
    'Your request is recorded. Whether it still waits could not be read.';

const _onTop = 'What you send now comes on top.';

/// The Demo's requests, each kept with its id; while [loses] the request is filed and its answer lost.
class _Events extends FakeEventRepository {
  final ids = <String>[];
  bool loses = false;
  Object? refuses;

  /// While true one request cannot be read by its id.
  bool hidesOne = false;

  /// While true what waits cannot be read.
  bool hidesWaiting = false;

  /// The newest [limit], as the server answers.
  @override
  Future<List<WorkspaceEvent>> fetchEvents(
    String workspaceId, {
    int limit = 100,
  }) async => (await super.fetchEvents(workspaceId)).take(limit).toList();

  @override
  Future<WorkspaceEvent?> fetchEvent(String eventId) async => hidesOne
      ? throw TimeoutException('the read is lost')
      : super.fetchEvent(eventId);

  @override
  Future<int> fetchWaitingHalfDays(
    String workspaceId, {
    required String memberId,
    required String period,
  }) async => hidesWaiting
      ? throw StateError('the requests could not be read')
      : super.fetchWaitingHalfDays(
          workspaceId,
          memberId: memberId,
          period: period,
        );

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

  Object? refuses;

  @override
  Future<void> confirmExpenseOccurrence({
    required String occurrenceId,
    required int amountCents,
    String reason = '',
    String? note,
  }) async {
    await super.confirmExpenseOccurrence(
      occurrenceId: occurrenceId,
      amountCents: amountCents,
      reason: reason,
      note: note,
    );
    if (loses) throw TimeoutException('the answer is lost');
  }

  /// The suppliers the server refuses as archived; one named on an agreement that is over is refused as well.
  final archived = <String>{};

  @override
  Future<void> setExpenseScheduleSupplier(
    String scheduleId,
    String? supplierId,
  ) async {
    final stands = (await fetchExpenseSchedules(
      'ws-1',
    )).singleWhere((s) => s.id == scheduleId);
    if (stands.status == ScheduleStatus.rejected ||
        stands.status == ScheduleStatus.ended) {
      throw const PostgrestException(
        message: 'this schedule no longer runs',
        code: PgCode.raiseException,
      );
    }
    if (archived.contains(supplierId)) {
      throw const PostgrestException(
        message: 'an archived supplier cannot be named',
        code: PgCode.raiseException,
      );
    }
    await super.setExpenseScheduleSupplier(scheduleId, supplierId);
  }

  @override
  Future<String> createExpenseSchedule(
    String workspaceId,
    ExpenseScheduleDraft draft, {
    required String requestId,
  }) async {
    ids.add(requestId);
    if (refuses case final refusal?) {
      Error.throwWithStackTrace(refusal, StackTrace.current);
    }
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

  /// The validators' answer to the agreement [id].
  void decide(String id, ScheduleStatus status) {
    final at = expenseSchedules.indexWhere((s) => s.id == id);
    final asked = expenseSchedules[at];
    expenseSchedules[at] = asked.moved(
      status: status,
      occurrencesDone: asked.occurrencesDone,
      nextDue: asked.nextDue,
    );
  }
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
        expect(
          find.textContaining('You already asked for 4 extra half-days'),
          findsOneWidget,
          reason: 'what arrived is seen',
        );
        expect(
          find.textContaining(_onTop),
          findsNothing,
          reason: 'what is sent again is the same request, not one more',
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
        expect(find.textContaining(_onTop), findsOneWidget);
        expect(
          events.ids,
          hasLength(2),
          reason: 'nothing is sent by opening the form',
        );
        await _leave(tester);
      },
    );

    testWidgets(
      'what waits is found however much happened since, and a read that fails is said',
      (tester) async {
        await events.requestQuotaExtension(
          'ws-1',
          requestId: 'long-ago',
          period: kTestPeriod,
          halfDays: 4,
        );
        final old = events.events.single;
        for (var i = 1; i <= 100; i++) {
          events.events.add(
            old.copyWith(
              id: 'later-$i',
              type: EventType.reservation,
              status: EventStatus.applied,
              createdAt: old.createdAt.add(Duration(minutes: i)),
            ),
          );
        }
        await pumpMoney(tester, events: events, retry: (_, _) => null);
        await open(tester);
        expect(
          find.textContaining('You already asked for 4 extra half-days'),
          findsOneWidget,
        );
        await _leave(tester);
        events.hidesWaiting = true;
        await open(tester);
        expect(_k('quota-request-waiting'), findsNothing);
        events.hidesWaiting = false;
        await _tap(tester, 'quota-request-waiting-retry');
        expect(_k('quota-request-waiting'), findsOneWidget);
        await _leave(tester);
      },
    );

    group('asked again after a lost answer', () {
      /// Sends 4, whose answer is lost, lets [meanwhile] happen to the request, and sends it again.
      Future<void> again(
        WidgetTester tester, {
        Future<void> Function(String id)? meanwhile,
      }) async {
        await pumpMoney(tester, events: events);
        await open(tester);
        events.loses = true;
        await ask(tester, '4');
        events.loses = false;
        await meanwhile?.call(events.events.single.id);
        await _tap(tester, 'money-submit-payment-2');
        expect(events.ids.toSet(), hasLength(1));
      }

      testWidgets(
        'a request that was declined is said so, and what is sent then is a new one',
        (tester) async {
          await again(
            tester,
            meanwhile: (id) => events.respond(id, accept: false),
          );
          expect(find.text(_gone), findsOneWidget);
          expect(
            find.text('Request sent — waiting for validation.'),
            findsNothing,
          );
          await ask(tester, '3');
          expect(events.ids.toSet(), hasLength(2));
          expect(
            [for (final e in events.events) (e.status, e.payload['half_days'])],
            [(EventStatus.rejected, 4), (EventStatus.pending, 3)],
          );
          expect(
            find.text('Request sent — waiting for validation.'),
            findsOneWidget,
          );
        },
      );

      testWidgets('a request that was approved is said so', (tester) async {
        await again(
          tester,
          meanwhile: (id) => events.respond(id, accept: true),
        );
        expect(find.text(_approved), findsOneWidget);
        expect(_k('quota-request-count'), findsNothing);
      });

      testWidgets(
        'what became of it cannot be read: it is recorded, and no more is claimed',
        (tester) async {
          events.hidesOne = true;
          await again(tester);
          expect(find.text(_unread), findsOneWidget);
          expect(_k('quota-request-count'), findsNothing);
          expect(events.events, hasLength(1));
        },
      );
    });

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

    Future<void> openList(
      WidgetTester tester, {
      FakeWorkspaceRepository? workspace,
      FakeSupplierRepository? suppliers,
    }) async {
      await pumpMoney(
        tester,
        money: money,
        workspace: workspace,
        extraOverrides: [
          if (suppliers != null)
            supplierRepositoryProvider.overrideWithValue(suppliers),
        ],
      );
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

    /// Chooses the supplier that reads [label].
    Future<void> choose(WidgetTester tester, String label) async {
      await _tap(tester, 'schedule-supplier');
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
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

    /// The entries take neither a tap nor a key.
    Future<void> rests(WidgetTester tester, String key) async {
      await tester.ensureVisible(_k(key));
      await tester.tap(_k(key), warnIfMissed: false);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse, reason: '$key rests');
    }

    testWidgets(
      'the entries rest while the answer is missing: what is sent again is what was sent',
      (tester) async {
        await openList(tester);
        await _tap(tester, 'schedule-new');
        expenses.loses = true;
        await fill(tester);
        await rests(tester, 'schedule-title');
        await rests(tester, 'schedule-amount');
        await rests(tester, 'schedule-every');
        expenses.loses = false;
        await _tap(tester, 'schedule-submit');
        expect(expenses.ids.toSet(), hasLength(1));
        expect([for (final s in money.expenseSchedules) s.amountCents], [3999]);
      },
    );

    testWidgets(
      'left without an answer: the list shows the one that stands, and the form opened again goes on with it',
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
        expect(find.text(_unanswered), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Internet'), findsOneWidget);
        await rests(tester, 'schedule-title');
        await _tap(tester, 'schedule-submit');
        expect(expenses.ids.toSet(), hasLength(1));
        expect(money.expenseSchedules, hasLength(1));

        await tester.pump(const Duration(seconds: 6)); // the notice goes
        await tester.pumpAndSettle();
        await _tap(tester, 'schedule-new');
        expect(find.text(_unanswered), findsNothing);
        expect(
          find.widgetWithText(TextField, 'Internet'),
          findsNothing,
          reason: 'the next one starts empty',
        );
      },
    );

    testWidgets('a refusal takes nothing: the corrected entries are a request of their own', (
      tester,
    ) async {
      await openList(tester);
      await _tap(tester, 'schedule-new');
      expenses.refuses = const PostgrestException(
        message: 'x',
        code: DkCode.dkn01,
      );
      await fill(tester);
      expect(find.text(_unanswered), findsNothing);
      expenses.refuses = null;
      await fill(tester, amount: '45');
      expect(expenses.ids.toSet(), hasLength(2));
      expect([for (final s in money.expenseSchedules) s.amountCents], [4500]);
    });

    group('with its supplier', () {
      /// Opens the form with two suppliers to choose from and names the first.
      Future<void> openWithSupplier(WidgetTester tester) async {
        final workspace = FakeWorkspaceRepository.withWorkspace(
          featureFlags: {'services': true, 'supplyExpenses': true},
        );
        final suppliers = FakeSupplierRepository()
          ..suppliers.addAll(const [
            Supplier(id: 'acme', number: '1', name: 'ACME'),
            Supplier(id: 'orange', number: '2', name: 'Orange'),
          ]);
        await openList(
          tester,
          workspace: workspace,
          suppliers: suppliers,
        );
        await _tap(tester, 'schedule-new');
        await choose(tester, '1 · ACME');
      }

      testWidgets(
        'declined while the answer was missing: said so, and what is sent then is a new agreement',
        (tester) async {
          await openWithSupplier(tester);
          expenses.loses = true;
          await fill(tester);
          expenses.loses = false;
          expect(_k('schedule-supplier'), findsOneWidget);
          money.decide(money.expenseSchedules.single.id, ScheduleStatus.rejected);
          await _tap(tester, 'schedule-submit');
          expect(find.text(_gone), findsOneWidget);
          expect(find.textContaining('Nothing was saved'), findsNothing);
          expect(find.text(_unanswered), findsNothing);
          expect(expenses.ids.toSet(), hasLength(1));

          await fill(tester, amount: '45');
          expect(expenses.ids.toSet(), hasLength(2));
          expect(
            [
              for (final s in money.expenseSchedules)
                (s.status, s.amountCents, s.supplierId),
            ],
            [
              (ScheduleStatus.rejected, 3999, null),
              (ScheduleStatus.pending, 4500, 'acme'),
            ],
          );
        },
      );

      testWidgets(
        'approved while the answer was missing: said so, and its supplier is written',
        (tester) async {
          await openWithSupplier(tester);
          expenses.loses = true;
          await fill(tester);
          expenses.loses = false;
          money.decide(money.expenseSchedules.single.id, ScheduleStatus.active);
          await _tap(tester, 'schedule-submit');
          expect(find.text(_approved), findsOneWidget);
          expect(money.expenseSchedules.single.supplierId, 'acme');
          expect(_k('schedule-title'), findsNothing);
        },
      );

      testWidgets(
        'a supplier that is refused: the agreement is recorded and said so, and another supplier goes on the same one',
        (tester) async {
          expenses.archived.add('acme');
          await openWithSupplier(tester);
          await fill(tester);
          expect(money.expenseSchedules, hasLength(1));
          expect(find.textContaining('Nothing was saved'), findsNothing);
          expect(
            find.textContaining(
              'The recurring expense is recorded, but its supplier was not taken.',
            ),
            findsWidgets,
          );
          await rests(tester, 'schedule-title');
          await choose(tester, '2 · Orange');
          await _tap(tester, 'schedule-submit');
          expect(expenses.ids.toSet(), hasLength(1));
          expect(money.expenseSchedules.single.supplierId, 'orange');
          expect(
            find.text('Scheduled — waiting for the validators to confirm it.'),
            findsOneWidget,
          );
        },
      );
    });
  });

  testWidgets(
    'a due expense that was confirmed and not answered is read again: nothing is left to confirm',
    (tester) async {
      final money = _Money()
        ..expenseOccurrences.add(
          ExpenseOccurrence(
            id: 'due',
            scheduleId: 'internet',
            workspaceId: 'ws-1',
            memberId: 'member-1',
            dueOn: DateTime.utc(2026, 8),
            amountCents: 3999,
            scheduleTitle: 'Internet',
            scheduledAmountCents: 3999,
          ),
        );
      money.expenses.loses = true;
      await pumpMoney(tester, money: money);
      await _tap(tester, 'occurrence-confirm-due');
      expect(money.confirmedOccurrences, hasLength(1));
      expect(_k('occurrence-confirm-due'), findsNothing);
    },
  );
}
