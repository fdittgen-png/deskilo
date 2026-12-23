// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hand-over to the accountant asks for the check of the period first: Save waits for it, differences go out with a
// tick, a part without an answer or a check older than the newest change has to run again. On a phone and at the desk.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/features/money/domain/accountant_csv.dart';
import 'package:deskilo/features/money/domain/accountant_handoff.dart';
import 'package:deskilo/features/money/domain/period_check.dart';
import 'package:deskilo/features/money/presentation/widgets/accountant_handoff_preflight.dart';
import 'package:deskilo/features/money/presentation/widgets/handoff_period_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'period_check_answers.dart';

/// The two widths every state is looked at.
const _widths = [390.0, 1280.0];

/// What one opened hand-over did: its check, what it answered, and the addresses it opened.
typedef _Opened = ({
  HandoffPeriodCheck check,
  List<bool> results,
  List<String> paths,
});

/// Opens the hand-over of an empty, clean file with [reader] behind its check.
Future<_Opened> _open(
  WidgetTester tester,
  PeriodCheckReader reader, {
  double width = 390,
  String? siteName,
}) async {
  final at = DateTime.utc(2026, 6);
  final report = buildAccountantHandoff(
    invoices: const [],
    matches: const {},
    csv: buildAccountantCsv(
      invoices: const [],
      matches: const {},
      generatedAt: at,
      workspaceName: 'W',
    ),
    generatedAt: at,
  );
  final results = <bool>[];
  final paths = <String>[];
  final check = HandoffPeriodCheck(
    read: () async => (
      check: await reader.read(
        'ws-1',
        's1',
        DateTime(2026),
        DateTime(2026, 12, 31),
      ),
      siteName: siteName,
    ),
    onOpen: paths.add,
  );
  addTearDown(check.dispose);
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () async => results.add(
          await showAccountantHandoffPreflight(context, report, check: check),
        ),
        child: const Text('go'),
      ),
    ),
    size: Size(width, 1600),
    locale: const Locale('en'),
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
  return (check: check, results: results, paths: paths);
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Whether Save can be pressed.
bool _canSave(WidgetTester tester) =>
    tester.widget<FilledButton>(_key('handoff-save')).onPressed != null;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _again(WidgetTester tester) =>
    _tap(tester, find.text('Run the check again'));

/// The file about the check, as the accountant reads it.
Map<String, Object?> _file(_Opened opened) =>
    jsonDecode(opened.check.file) as Map<String, Object?>;

/// A server that has not answered yet.
class _Waiting implements PeriodCheckReader {
  final answer = Completer<PeriodCheck>();

  @override
  Future<PeriodCheck> read(
    String workspaceId,
    String issuerSiteId,
    DateTime from,
    DateTime to,
  ) => answer.future;
}

void main() {
  for (final width in _widths) {
    group('at ${width.toInt()} px', () {
      testWidgets(
        'Save waits for the check, and a clean one lets the file go',
        (tester) async {
          final server = _Waiting();
          final opened = await _open(tester, server, width: width);
          expect(_key('handoff-check-running'), findsOneWidget);
          expect(_canSave(tester), isFalse);

          server.answer.complete(PeriodCheck.fromJson(periodAnswer()));
          await tester.pumpAndSettle();
          expect(find.text('The period adds up.'), findsOneWidget);
          expect(_key('handoff-check-accept'), findsNothing);
          await _tap(tester, _key('handoff-save'));
          expect(opened.results, [true]);
          expect(_file(opened)['result'], 'clean');
        },
      );

      testWidgets('differences are shown and go out with a tick only', (
        tester,
      ) async {
        final opened = await _open(
          tester,
          ScriptedPeriodCheck([
            periodAnswer(
              provider: differentPart([captured('p1')]),
              exports: differentPart([neverSent('1'), changedAfter('2')]),
            ),
          ]),
          width: width,
        );
        expect(find.text('2 differences to look at'), findsOneWidget);
        expect(
          find.text('1 document goes out for the first time.'),
          findsOneWidget,
        );
        expect(_canSave(tester), isFalse);

        await _tap(tester, _key('handoff-check-accept'));
        await _tap(tester, _key('handoff-save'));
        expect(opened.results, [true]);
        final file = _file(opened);
        expect(file['result'], 'differences');
        expect(file['differences'], 2);
        expect(file['documents_sent_for_the_first_time'], 1);
        expect(file['sent_with_differences'], isTrue);
        expect(file['sent_without_complete_check'], isFalse);
      });

      testWidgets('a part without an answer asks to run the check again', (
        tester,
      ) async {
        final opened = await _open(
          tester,
          ScriptedPeriodCheck([
            periodAnswer(postings: unavailablePart('read_failed')),
            periodAnswer(),
          ]),
          width: width,
        );
        expect(_key('handoff-check-incomplete'), findsOneWidget);
        expect(_key('handoff-check-accept'), findsNothing);
        expect(_canSave(tester), isFalse);

        await _again(tester);
        expect(_key('handoff-check-incomplete'), findsNothing);
        await _tap(tester, _key('handoff-save'));
        expect(opened.results, [true]);
      });

      testWidgets('books that changed since the check stop the save', (
        tester,
      ) async {
        final opened = await _open(
          tester,
          ScriptedPeriodCheck([periodAnswer(), periodAnswer(digest: 'd2')]),
          width: width,
        );
        await _tap(tester, _key('handoff-save'));
        expect(opened.results, isEmpty);
        expect(_key('handoff-check-outdated'), findsOneWidget);
        expect(_canSave(tester), isFalse);

        await _again(tester);
        await _tap(tester, _key('handoff-save'));
        expect(opened.results, [true]);
        expect((_file(opened)['check']! as Map)['digest'], 'd2');
      });
    });
  }

  testWidgets(
    'a check that never answers can be left out, and the file says so',
    (tester) async {
      final opened = await _open(tester, ScriptedPeriodCheck([null]));
      expect(_key('handoff-check-failed'), findsOneWidget);
      expect(_key('handoff-check-accept'), findsNothing);

      await _again(tester);
      expect(_canSave(tester), isFalse);
      await _tap(tester, _key('handoff-check-accept'));
      await _tap(tester, _key('handoff-save'));
      expect(opened.results, [true]);
      final file = _file(opened);
      expect(file['result'], 'not_read');
      expect(file['sent_without_complete_check'], isTrue);
      expect(file.containsKey('check'), isFalse);
    },
  );

  testWidgets('a check that can no longer be read on Save stops the file', (
    tester,
  ) async {
    final opened = await _open(
      tester,
      ScriptedPeriodCheck([periodAnswer(), null]),
    );
    await _tap(tester, _key('handoff-save'));
    expect(opened.results, isEmpty);
    expect(_key('handoff-check-failed'), findsOneWidget);
    expect(_canSave(tester), isFalse);
  });

  testWidgets('what was ticked for one answer does not count for the next', (
    tester,
  ) async {
    await _open(
      tester,
      ScriptedPeriodCheck([
        periodAnswer(provider: differentPart([captured('p1')])),
        periodAnswer(
          provider: differentPart([captured('p1'), captured('p2')]),
          digest: 'd2',
        ),
      ]),
    );
    await _tap(tester, _key('handoff-check-accept'));
    await _tap(tester, _key('handoff-save'));
    expect(_key('handoff-check-outdated'), findsOneWidget);
    await _again(tester);
    // the whole and its one part say the same number
    expect(find.text('2 differences to look at'), findsNWidgets(2));
    expect(_canSave(tester), isFalse);
  });

  testWidgets('a business that records no hand-overs is not held up', (
    tester,
  ) async {
    final opened = await _open(
      tester,
      ScriptedPeriodCheck([
        periodAnswer(exports: unavailablePart('exports_not_logged')),
      ]),
    );
    expect(_key('period-check-cleanExportsNotLogged'), findsOneWidget);
    expect(_key('handoff-check-incomplete'), findsNothing);
    await _tap(tester, _key('handoff-save'));
    expect(opened.results, [true]);
    expect(_file(opened)['result'], 'clean_exports_not_logged');
  });

  testWidgets('a difference leads to its document, and more sites are said', (
    tester,
  ) async {
    final opened = await _open(
      tester,
      ScriptedPeriodCheck([
        periodAnswer(exports: differentPart([changedAfter('2')])),
      ]),
      siteName: 'Atelier',
    );
    expect(_key('period-check-scope'), findsOneWidget);
    await _tap(tester, _key('period-check-exports-difference-0'));
    expect(opened.paths, ['/invoices/2']);
  });

  test(
    'the file keeps the codes and leaves the server’s sentences out',
    () async {
      final check = HandoffPeriodCheck(
        read: () async => (
          check: PeriodCheck.fromJson(
            periodAnswer(postings: unavailablePart('read_failed')),
          ),
          siteName: null,
        ),
        onOpen: (_) {},
      );
      addTearDown(check.dispose);
      await check.run();
      expect(check.file, contains('read_failed'));
      expect(check.file, isNot(contains('English sentence')));
    },
  );
}
