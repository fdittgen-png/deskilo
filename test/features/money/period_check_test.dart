// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a period adds up, on the accounting page: clean, differences, not checked and out of date, on a phone and at
// the desk. Whatever the app does not know, or could not read, never reads as clean.
import 'dart:async';

import 'package:deskilo/app/business_day_wiring.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/period_check.dart';
import 'package:deskilo/features/money/domain/period_check_handover.dart';
import 'package:deskilo/features/money/presentation/screens/accounting_status.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/period_check_providers.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/pump_app.dart';
import 'period_check_answers.dart';

const _studio = Site(
  id: 's1',
  workspaceId: 'ws-1',
  name: 'Atelier',
  isDefault: true,
);
const _annexe = Site(id: 's2', workspaceId: 'ws-1', name: 'Annexe');

/// The two widths every state is looked at.
const _widths = [390.0, 1280.0];

/// Opens the accounting page of a business that keeps a book, read by someone who may see the finances.
Future<void> _open(
  WidgetTester tester,
  PeriodCheckReader reader, {
  double width = 390,
  List<Site> sites = const [_studio],
  Set<String> features = const {accountingBookKey},
  Set<WorkspacePermission> permissions = const {
    WorkspacePermission.viewFinances,
  },
  String workspaceId = 'ws-1',
  DateTime? now,
  List<Override> overrides = const [],
}) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: SingleChildScrollView(
            child: AccountingStatusGrid(
              workspaceId: workspaceId,
              isOwner: true,
              bankDoor: null,
              shown: (periods: false, vat: false, numbers: false),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/invoices/:id',
        builder: (_, s) =>
            Scaffold(body: Text('invoice ${s.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/invoices/customer/:id',
        builder: (_, s) =>
            Scaffold(body: Text('customer ${s.pathParameters['id']}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: Size(width, 2400),
    locale: const Locale('en'),
    overrides: [
      clockProvider.overrideWithValue(
        FixedClock(now ?? DateTime(2026, 6, 2, 10)),
      ), realClockProvider.overrideWithValue(
        FixedClock(now ?? DateTime(2026, 6, 2, 10)),
      ),
      enabledFeatureKeysProvider.overrideWithValue(features),
      myPermissionsProvider.overrideWithValue(permissions),
      sitesProvider.overrideWith((ref) async => sites),
      invoicingBusinessProvider.overrideWithValue((
        id: workspaceId,
        currency: 'EUR',
        country: 'FR',
        dayOf: (d) => DateTime(d.year, d.month, d.day),
      )),
      periodCheckReaderProvider.overrideWithValue(reader),
      ...overrides,
    ],
  );
  await tester.pump();
  await tester.pump();
}

/// Runs the check and waits for its answer.
Future<void> _run(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('period-check-run')));
  await tester.pump();
  await tester.pump();
}

Finder _key(String key) => find.byKey(ValueKey(key));

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data!;

void main() {
  group('the answer', () {
    PeriodCheck read(Map<String, Object?> answer) =>
        PeriodCheck.fromJson(answer);

    test('five clean parts are clean, and the table keeps what is not 0', () {
      final check = read(periodAnswer());
      expect(check.verdict, PeriodCheckVerdict.clean);
      final eur = check.section(PeriodCheckPart.receivables).currencies.single;
      expect(eur.owed.movements.map((m) => m.move), [
        PeriodCheckMove.invoiced,
        PeriodCheckMove.paid,
      ]);
      expect((eur.owed.openingCents, eur.owed.closingCents), (10000, 12000));
      expect(eur.unspent!.closingCents, 2000);
    });

    test('a part that is missing, or a state nobody knows, is not checked', () {
      expect(
        read(periodAnswer()..remove('checks')).verdict,
        PeriodCheckVerdict.notChecked,
      );
      expect(
        read(periodAnswer(provider: cleanPart({'state': 'splendid'}))).verdict,
        PeriodCheckVerdict.notChecked,
      );
      expect(
        read(periodAnswer(state: 'splendid')).verdict,
        PeriodCheckVerdict.notChecked,
      );
    });

    test(
      'a reason nobody knows is not checked, and what stands beside it is kept',
      () {
        final check = read(
          periodAnswer(
            exports: differentPart([
              changedAfter('1'),
              {
                'reason': 'eaten_by_the_dog',
                'document_id': 'x',
                'number': 'F-x',
              },
            ]),
          ),
        );
        expect(check.verdict, PeriodCheckVerdict.notChecked);
        expect(
          check.section(PeriodCheckPart.exports).differences,
          hasLength(2),
        );
        final blocked = periodAnswer(
          postings: differentPart([
            {'reason': 'blocked', 'block': 'moonPhase', 'subject': 'F-1'},
          ]),
        );
        expect(read(blocked).verdict, PeriodCheckVerdict.notChecked);
        final known = periodAnswer(
          postings: cleanPart({
            'known': [
              {'reason': 'something_new'},
            ],
          }),
        );
        expect(read(known).verdict, PeriodCheckVerdict.notChecked);
      },
    );

    test('an answer that contradicts itself is not checked', () {
      expect(
        read(
          periodAnswer(
            provider: cleanPart({
              'differences': [captured('p1')],
            }),
          ),
        ).verdict,
        PeriodCheckVerdict.notChecked,
      );
      expect(
        read(periodAnswer(provider: differentPart(const []))).verdict,
        PeriodCheckVerdict.notChecked,
      );
      final wrong = cleanPart({
        'currencies': [
          {
            'currency': 'EUR',
            'opening_cents': 1,
            'movements': <String, Object?>{},
            'closing_cents': 2,
          },
        ],
      });
      expect(
        read(periodAnswer(receivables: wrong)).verdict,
        PeriodCheckVerdict.notChecked,
      );
    });

    test('an answer without a digest is no answer', () {
      expect(() => read(periodAnswer()..remove('digest')), throwsException);
      expect(() => read(periodAnswer(digest: '')), throwsFormatException);
    });

    test(
      'a payment that two parts report is listed once, under the provider',
      () {
        final check = read(
          periodAnswer(
            provider: differentPart([captured('p1')]),
            checks: differentPart([
              {
                'reason': 'captured_payment_uncredited',
                'subject': 'p1',
                'detail': 'English',
              },
              {
                'reason': 'captured_payment_uncredited',
                'subject': 'p2',
                'detail': 'English',
              },
            ]),
          ),
        );
        expect(
          check.section(PeriodCheckPart.checks).differences.single.subject,
          'p2',
        );
        expect(check.section(PeriodCheckPart.checks).shownUnderProvider, 1);
        expect(check.differenceCount, 2);
      },
    );

    test('no export log is a state of its own, and any other missing part is not checked', () {
      expect(
        read(periodAnswer(exports: unavailablePart('exports_not_logged')))
            .verdict,
        PeriodCheckVerdict.cleanExportsNotLogged,
      );
      expect(
        read(periodAnswer(exports: unavailablePart('57014'))).verdict,
        PeriodCheckVerdict.notChecked,
      );
      expect(
        read(
          periodAnswer(
            checks: unavailablePart('57014'),
            exports: unavailablePart('exports_not_logged'),
          ),
        ).verdict,
        PeriodCheckVerdict.notChecked,
      );
      expect(
        read(
          periodAnswer(
            provider: differentPart([captured('p1')]),
            exports: unavailablePart('exports_not_logged'),
          ),
        ).verdict,
        PeriodCheckVerdict.differences,
      );
    });

    test(
      'the hand-over counts no document that goes out for the first time',
      () {
        final first = HandoverCheck(
          read(
            periodAnswer(
              exports: differentPart([neverSent('1'), neverSent('2')]),
            ),
          ),
        );
        expect(
          (first.firstTime, first.differenceCount, first.ask),
          (2, 0, HandoverCheckAsk.nothing),
        );
        final changed = HandoverCheck(
          read(
            periodAnswer(
              exports: differentPart([neverSent('1'), changedAfter('2')]),
            ),
          ),
        );
        expect((changed.firstTime, changed.differenceCount), (1, 1));
        expect(changed.ask, HandoverCheckAsk.acceptDifferences);
        expect(const HandoverCheck(null).ask, HandoverCheckAsk.runAgain);
      },
    );
  });

  for (final width in _widths) {
    group('at ${width.toInt()} px', () {
      testWidgets(
        'nothing runs until the person asks; then a clean month shows its table',
        (tester) async {
          final reader = ScriptedPeriodCheck([periodAnswer()]);
          await _open(tester, reader, width: width);
          expect(reader.asked, isEmpty);
          expect(_key('period-check-verdict'), findsNothing);

          await _run(tester);
          // the month before today, for the only issuer
          expect(reader.asked.single, (
            workspaceId: 'ws-1',
            siteId: 's1',
            from: DateTime(2026, 5),
            to: DateTime(2026, 5, 31),
          ));
          expect(
            _textOf(tester, 'period-check-verdict'),
            'The period adds up.',
          );
          expect(
            _textOf(tester, 'period-check-EUR-opening'),
            contains('100.00'),
          );
          expect(
            _textOf(tester, 'period-check-EUR-0-invoiced'),
            contains('50.00'),
          );
          expect(_textOf(tester, 'period-check-EUR-1-paid'), contains('30.00'));
          expect(find.text('Voided'), findsNothing); // 0
          expect(
            _textOf(tester, 'period-check-EUR-closing'),
            contains('120.00'),
          );
          expect(
            _textOf(tester, 'period-check-unspent-EUR'),
            contains('20.00'),
          );
          expect(_key('period-check-scope'), findsNothing); // one site
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'each difference opens its document, and what is known and correct stands apart',
        (tester) async {
          final reader = ScriptedPeriodCheck([
            periodAnswer(
              postings: differentPart(
                [
                  {
                    'reason': 'no_posting',
                    'document_id': 'i7',
                    'number': 'F-7',
                    'currency': 'EUR',
                    'total_cents': 9900,
                    'block': 'missingRate',
                  },
                  {
                    'reason': 'blocked',
                    'block': 'unmappedRole',
                    'subject': 'revenue',
                  },
                ],
                known: [
                  {
                    'reason': 'tax_point_other_month',
                    'document_id': 'i8',
                    'number': 'F-8',
                    'currency': 'EUR',
                    'tax_cents': 700,
                  },
                ],
              ),
              provider: differentPart([captured('p1')]),
              checks: differentPart([
                {
                  'reason': 'captured_payment_uncredited',
                  'subject': 'p1',
                  'detail': 'captured English words',
                },
              ]),
            ),
          ]);
          await _open(tester, reader, width: width);
          await _run(tester);
          expect(
            _textOf(tester, 'period-check-verdict'),
            '3 differences to look at',
          );
          expect(
            find.text('No exchange rate is recorded for F-7.'),
            findsOneWidget,
          );
          expect(find.textContaining('No account is set for'), findsOneWidget);
          expect(
            find.textContaining('F-8: €7.00 of tax belongs to another month.'),
            findsOneWidget,
          );
          expect(_key('period-check-known-postings'), findsOneWidget);
          expect(_key('period-check-see-provider'), findsOneWidget);
          expect(find.textContaining('English'), findsNothing);
          expect(tester.takeException(), isNull);

          await tester.tap(_key('period-check-provider-difference-0'));
          await tester.pumpAndSettle();
          expect(find.text('customer m1'), findsOneWidget);
          tester.element(find.text('customer m1')).pop();
          await tester.pumpAndSettle();
          // the answer is still there
          await tester.tap(_key('period-check-postings-difference-0'));
          await tester.pumpAndSettle();
          expect(find.text('invoice i7'), findsOneWidget);
        },
      );

      testWidgets('a part without an answer never reads as clean', (
        tester,
      ) async {
        final reader = ScriptedPeriodCheck([
          periodAnswer(checks: unavailablePart('57014')),
          null,
          periodAnswer(),
        ]);
        await _open(tester, reader, width: width);
        await _run(tester);
        expect(_key('period-check-notChecked'), findsOneWidget);
        expect(_key('period-check-failed-checks'), findsOneWidget);
        expect(find.text('The period adds up.'), findsNothing);
        expect(find.textContaining('English'), findsNothing);

        await _run(tester); // no answer at all: the one before is gone too
        expect(_key('period-check-failed'), findsOneWidget);
        expect(_key('period-check-shorter'), findsOneWidget);
        expect(_key('period-check-verdict'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Run the check again').last);
        await tester.pump();
        await tester.pump();
        expect(_key('period-check-clean'), findsOneWidget);
      });

      testWidgets(
        'asked again, it says whether the earlier answer was out of date',
        (tester) async {
          final reader = ScriptedPeriodCheck([
            periodAnswer(),
            periodAnswer(readAt: '2026-06-02T09:00:00Z'),
            periodAnswer(
              digest: 'd2',
              readAt: '2026-06-02T10:00:00Z',
              provider: differentPart([captured('p1')]),
            ),
          ]);
          await _open(tester, reader, width: width);
          await _run(tester);
          expect(_key('period-check-unchanged'), findsNothing);
          await _run(tester);
          expect(_key('period-check-unchanged'), findsOneWidget);
          await _run(tester);
          expect(_key('period-check-changed'), findsOneWidget);
          expect(
            _textOf(tester, 'period-check-verdict'),
            '1 difference to look at',
          );
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'without an export log it says so in plain words and asks for nothing',
        (tester) async {
          final reader = ScriptedPeriodCheck([
            periodAnswer(exports: unavailablePart('exports_not_logged')),
          ]);
          await _open(tester, reader, width: width);
          await _run(tester);
          expect(_key('period-check-cleanExportsNotLogged'), findsOneWidget);
          expect(
            _textOf(tester, 'period-check-not-logged'),
            contains('This is a setting, not an error.'),
          );
          expect(_key('period-check-failed-exports'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    });
  }

  testWidgets('a long list shows its first lines, and all of them when asked', (
    tester,
  ) async {
    final reader = ScriptedPeriodCheck([
      periodAnswer(
        exports: differentPart([for (var i = 0; i < 12; i++) neverSent('$i')]),
      ),
    ]);
    await _open(tester, reader);
    await _run(tester);
    expect(_key('period-check-exports-difference-4'), findsOneWidget);
    expect(_key('period-check-exports-difference-5'), findsNothing);
    await tester.tap(_key('period-check-exports-difference-all'));
    await tester.pump();
    expect(_key('period-check-exports-difference-11'), findsOneWidget);
  });

  testWidgets(
    'with a second site the person chooses the issuer and reads what covers only it',
    (tester) async {
      final reader = ScriptedPeriodCheck([periodAnswer()]);
      await _open(tester, reader, sites: const [_annexe, _studio]);
      await _run(tester);
      expect(
        reader.asked.single.siteId,
        's1',
      ); // the default site, not the first
      expect(
        _textOf(tester, 'period-check-scope'),
        contains('cover only Atelier'),
      );

      await tester.tap(_key('period-check-site'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Annexe').last);
      await tester.pumpAndSettle();
      expect(
        _key('period-check-verdict'),
        findsNothing,
      ); // the answer was about the other one
      await _run(tester);
      expect(reader.asked.last.siteId, 's2');
    },
  );

  testWidgets(
    'an answer that comes after another issuer was chosen is dropped',
    (tester) async {
      final late = _HeldCheck();
      await _open(tester, late, sites: const [_studio, _annexe]);
      await tester.tap(_key('period-check-run'));
      await tester.pump();
      expect(_key('period-check-running'), findsOneWidget);
      await tester.tap(_key('period-check-site'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Annexe').last);
      await tester.pumpAndSettle();
      late.answer.complete(PeriodCheck.fromJson(periodAnswer()));
      await tester.pump();
      expect(_key('period-check-verdict'), findsNothing);
    },
  );

  testWidgets(
    'the month before and the last day to choose are the business\'s, not the device\'s',
    (tester) async {
      final reader = ScriptedPeriodCheck([periodAnswer()]);
      // New Year's Day on the device, still 31 December in Pago Pago: another month and another year
      await _open(
        tester,
        reader,
        now: DateTime(2027, 1, 1, 0, 30),
        overrides: [
          readyWorkspaceContextProvider.overrideWithValue(null),
          currentWorkspaceProvider.overrideWith(
            (ref) async => const Workspace(
              id: 'ws-1',
              name: 'Atelier',
              countryCode: 'FR',
              currencyCode: 'EUR',
              timezone: 'Pacific/Pago_Pago',
              inviteCode: 'x',
            ),
          ),
          businessDayFromApp,
        ],
      );
      await tester.tap(_key('period-check-period'));
      await tester.pumpAndSettle();
      final picker = tester.widget<DateRangePickerDialog>(
        find.byType(DateRangePickerDialog),
      );
      expect(
        picker.initialDateRange,
        DateTimeRange(start: DateTime(2026, 11), end: DateTime(2026, 11, 30)),
      );
      expect(picker.firstDate, DateTime(2016));
      expect(picker.lastDate, DateTime(2026, 12, 31));

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      await _run(tester);
      expect(
        (reader.asked.single.from, reader.asked.single.to),
        (DateTime(2026, 11), DateTime(2026, 11, 30)),
      );
    },
  );

  testWidgets(
    'without a book, or without the finances, the page has no such section',
    (tester) async {
      final reader = ScriptedPeriodCheck([periodAnswer()]);
      await _open(tester, reader, features: const {});
      expect(_key('period-check'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await _open(tester, reader, permissions: const {});
      expect(_key('period-check'), findsNothing);
    },
  );
}

/// Answers when the test says so.
class _HeldCheck implements PeriodCheckReader {
  final answer = Completer<PeriodCheck>();

  @override
  Future<PeriodCheck> read(
    String workspaceId,
    String issuerSiteId,
    DateTime from,
    DateTime to,
  ) => answer.future;
}
