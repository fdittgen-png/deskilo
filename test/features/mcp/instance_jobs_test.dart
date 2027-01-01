// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fourth tab of the operator's Diagnostics page: what each job of the installation does in plain words, when it last ran,
// what it did and what is stuck, at a phone, a tablet and a desk window. A stuck job opens to its records with their ids
// to copy. A database without a scheduler says what does not run; a server that does not know the jobs says so.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/core/instance/instance_jobs.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/mcp/presentation/diagnostics_screen.dart';
import 'package:deskilo/features/workspace/domain/workspace_clock.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _id = '5b0c7a52-1f4e-4d8e-9a51-0c6f2e9d7b31';

/// The times of the tests, in the reader's zone.
final _morning = DateTime(2026, 12, 20, 6, 15);
final _dayBefore = DateTime(2026, 12, 19, 6, 15);

/// Jobs in every state the server says, in the order it gives them: the page puts them in its own.
InstallationJobs _all() => InstallationJobs(
  scheduler: true,
  historySince: _dayBefore,
  jobs: [
    InstallationJob(name: 'billing-invoices', state: JobState.failed, lastRun: _morning, lastSuccess: _dayBefore, failedAt: _morning, failedReason: 'cut_off'),
    InstallationJob(name: 'session-offers', state: JobState.late, lastRun: _dayBefore, lastSuccess: _dayBefore),
    InstallationJob(
      name: 'payment-reminders',
      state: JobState.stuck,
      lastRun: _morning,
      lastSuccess: _morning,
      done: 14,
      doneSince: _dayBefore,
      stuck: 2,
      stuckSince: _dayBefore,
      records: [(kind: 'invoice', id: _id, reason: 'bad_value', since: _dayBefore)],
    ),
    const InstallationJob(name: 'member-terms', state: JobState.missing),
    InstallationJob(name: 'session-notices', state: JobState.off, lastRun: _dayBefore, lastSuccess: _dayBefore),
    const InstallationJob(name: 'counter-journal-sign', state: JobState.notSetUp),
    const InstallationJob(name: 'stock-cycle-counts', state: JobState.neverRan),
    InstallationJob(name: 'invoice-originals-sweep', state: JobState.fine, lastRun: _morning, lastSuccess: _morning, found: 3),
    InstallationJob(name: 'from-tomorrow', state: JobState.unknown, lastRun: _morning, lastSuccess: _morning),
  ],
);

/// A server that does not answer as long as [down] is set.
class _Server extends FakeInstanceRepository {
  bool down = false;

  @override
  Future<InstallationJobs?> jobs() => down ? Future.error(StateError('no answer')) : super.jobs();
}

/// Presses [target] and lets the page settle.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target); // the bar of the tabs scrolls on a phone
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Opens the tab on [server] at [size].
Future<void> _open(WidgetTester tester, FakeInstanceRepository server, {Size size = const Size(390, 844), Locale locale = const Locale('en')}) async {
  await pumpApp(tester, const DiagnosticsScreen(), size: size, locale: locale,
      overrides: [
        ...standardTestOverrides(instance: server, pinFormats: false),
        ...formatPinOverrides(locale: locale.languageCode == 'de' ? 'de_DE' : 'en_GB'),
      ]);
  await tester.pumpAndSettle();
  await _tap(tester, find.byKey(const ValueKey('diagnostics-tab-jobs')));
}

/// The row of the job [name].
Finder _row(String name) => find.byKey(ValueKey('instance-job-$name'));

/// All the words in the row of the job [name].
String _words(WidgetTester tester, String name) =>
    [for (final t in tester.widgetList<Text>(find.descendant(of: _row(name), matching: find.byType(Text)))) t.data ?? ''].join('\n');

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  testWidgets('a business whose day is stuck is named with the day and the job, and leads to its page of the date', (tester) async {
    final server = _Server()
      ..jobsNow = _all()
      ..stuck = [
        const StuckBusiness(id: 'w-9', name: 'Bakery North', stopped: (day: '2027-01-31', job: 'deskilo-billing-invoices', code: DkCode.dkt06, reason: null)),
      ];
    final went = <String>[];
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const DiagnosticsScreen()),
      GoRoute(path: '${Routes.systemDate}/:business', builder: (_, state) {
        went.add(state.pathParameters['business']!);
        return const Scaffold(body: Text('its page'));
      }),
    ]);
    addTearDown(router.dispose);
    await pumpApp(tester, null, router: router, size: const Size(360, 780), textScale: 2, overrides: standardTestOverrides(instance: server));
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('diagnostics-tab-jobs')));
    final row = find.byKey(const ValueKey('stuck-business-w-9'));
    expect(find.descendant(of: row, matching: find.text('Bakery North')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.textContaining(en.instanceJobNameBillingInvoices)), findsOneWidget);
    expect(find.descendant(of: row, matching: find.textContaining('2027')), findsOneWidget);
    await _tap(tester, row);
    expect(went, ['w-9']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a job whose server function failed says when and under which number, and another says nothing of it', (tester) async {
    const number = '3f2504e0';
    await _open(tester, _Server()
      ..jobsNow = InstallationJobs(scheduler: true, historySince: _dayBefore, jobs: [
        InstallationJob(name: 'settlement-poll', state: JobState.fine, lastRun: _morning, lastSuccess: _morning,
            serviceFailedAt: _morning, serviceNumber: number),
        InstallationJob(name: 'session-offers', state: JobState.fine, lastRun: _morning, lastSuccess: _morning),
      ]));
    expect(_words(tester, 'settlement-poll'), contains(en.instanceJobServiceNumber(number)));
    expect(_words(tester, 'settlement-poll'), contains(en.instanceJobServiceFailed('').split('  ').first.replaceAll('.', '').trim()));
    expect(_words(tester, 'session-offers'), isNot(contains('server function')));
  });

  testWidgets('no stuck day, or a server that does not say it: no word of it', (tester) async {
    for (final stuck in [const <StuckBusiness>[], null]) {
      await _open(tester, _Server()..jobsNow = _all()..stuck = stuck);
      expect(find.text(en.systemDateStuck), findsNothing);
      expect(find.text(en.instanceJobsNeedYou), findsOneWidget);
    }
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.toInt()} px: every job in words, those that need somebody first', (tester) async {
      await _open(tester, _Server()..jobsNow = _all(), size: Size(width, 900));
      expect(find.text(en.instanceJobNamePaymentReminders), findsOneWidget);
      expect(find.text('payment-reminders'), findsNothing);
      expect(find.text('from-tomorrow'), findsOneWidget, reason: 'a job of a newer server keeps the name the server says');
      final needs = tester.getTopLeft(find.text(en.instanceJobsNeedYou)).dy;
      final quiet = tester.getTopLeft(find.text(en.instanceJobsRunning)).dy;
      for (final name in ['billing-invoices', 'session-offers', 'payment-reminders', 'member-terms', 'session-notices']) {
        expect(tester.getTopLeft(_row(name)).dy, inExclusiveRange(needs, quiet), reason: name);
      }
      for (final name in ['counter-journal-sign', 'stock-cycle-counts', 'invoice-originals-sweep', 'from-tomorrow']) {
        expect(tester.getTopLeft(_row(name)).dy, greaterThan(quiet), reason: name);
      }
      expect(find.byKey(const ValueKey('instance-jobs-no-scheduler')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('each job says what stands about it and its times', (tester) async {
    await _open(tester, _Server()..jobsNow = _all());
    final failed = _words(tester, 'billing-invoices');
    expect(failed, allOf(contains('failed and undid everything'), contains(en.instanceJobReasonCutOff)));
    expect(failed, allOf(contains('Last run: '), contains('Last went well: ')), reason: 'the last success was another run');
    expect(_words(tester, 'session-offers'), allOf(contains(en.instanceJobLate), isNot(contains('Last went well'))));
    expect(_words(tester, 'payment-reminders'), allOf(contains('2 stuck, the first since'), contains('14 done since')));
    expect(_words(tester, 'member-terms'), contains(en.instanceJobMissing));
    expect(_words(tester, 'session-notices'), contains(en.instanceJobOff));
    expect(_words(tester, 'counter-journal-sign'), contains(en.instanceJobNotSetUp));
    expect(_words(tester, 'stock-cycle-counts'), contains(en.instanceJobNeverRan));
    expect(_words(tester, 'invoice-originals-sweep'), allOf(contains('3 files found, nothing removed'), isNot(contains('stuck'))));
  });

  testWidgets('a stuck job opens to its records: the kind and the reason in words, and the id to copy', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _open(tester, _Server()..jobsNow = _all());
    expect(find.text(_id), findsNothing);
    await _tap(tester, find.text(en.instanceJobNamePaymentReminders));
    final record = find.byKey(const ValueKey('instance-job-record-$_id'));
    expect(find.descendant(of: record, matching: find.text(en.instanceJobKindInvoice)), findsOneWidget);
    expect(find.descendant(of: record, matching: find.text(en.instanceJobReasonBadValue)), findsOneWidget);
    expect(find.text(en.instanceJobStuckMore(1)), findsOneWidget, reason: 'two are stuck and one is listed');
    await _tap(tester, find.descendant(of: record, matching: find.byType(IconButton)));
    expect(copied, _id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('times stand as the reader writes them', (tester) async {
    await _open(tester, _Server()..jobsNow = _all(), locale: const Locale('de'));
    expect(_words(tester, 'session-offers'), allOf(contains('Letzter Lauf: '), contains('19. Dez. 2026'), contains('06:15')));
  });

  testWidgets('without a scheduler the page says what is not done, and what the app does instead', (tester) async {
    await _open(
      tester,
      _Server()
        ..jobsNow = const InstallationJobs(
          scheduler: false,
          jobs: [
            InstallationJob(name: 'payment-reminders', state: JobState.noScheduler, byApp: true),
            InstallationJob(name: 'session-offers', state: JobState.noScheduler),
          ],
        ),
    );
    expect(find.text(en.instanceJobsNoScheduler), findsOneWidget);
    expect(find.text(en.instanceJobsNotRunning), findsOneWidget);
    expect(find.text(en.instanceJobsNeedYou), findsNothing);
    expect(_words(tester, 'payment-reminders'), contains(en.instanceJobByApp));
    expect(_words(tester, 'session-offers'), contains(en.instanceJobNotDone));
  });

  testWidgets('a scheduler without any run on record is said', (tester) async {
    await _open(tester, _Server()..jobsNow = const InstallationJobs(scheduler: true, jobs: [InstallationJob(name: 'session-offers', state: JobState.neverRan)]));
    expect(find.byKey(const ValueKey('instance-jobs-no-history')), findsOneWidget);
  });

  testWidgets('no job, and a server that does not know them, are said', (tester) async {
    await _open(tester, _Server()..jobsNow = const InstallationJobs(scheduler: true, jobs: []));
    expect(find.text(en.instanceJobsNone), findsOneWidget);
  });

  testWidgets('an older server says that it does not know its jobs yet', (tester) async {
    await _open(tester, _Server()..jobsNow = null);
    expect(find.text(en.instanceJobsUnknown), findsOneWidget);
  });

  testWidgets('a server that does not answer can be asked again', (tester) async {
    final server = _Server()
      ..jobsNow = _all()
      ..down = true;
    await _open(tester, server);
    expect(find.text(en.instanceJobNamePaymentReminders), findsNothing);
    server.down = false;
    await _tap(tester, find.text(en.commonRetry));
    expect(find.text(en.instanceJobNamePaymentReminders), findsOneWidget);
  });
}
