// SPDX-License-Identifier: AGPL-3.0-or-later
//
// After an own write the reads the registry names are repeated: the page keeps
// its editing button at rest until the new value is there, whether the read is
// slow, fails, or is overtaken by a second save.
import 'dart:async';

import 'package:deskilo/core/realtime/invalidation_map.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/core/realtime/saved_to.dart';
import 'package:deskilo/core/state/settled_value.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The answers of the server, each given when the test says so.
final _asked = <Completer<String>>[];

/// A read of one record; [_table] is what it shows.
final _record = FutureProvider.autoDispose.family<String, String>((ref, id) {
  _asked.add(Completer<String>());
  return _asked.last.future;
}, retry: (_, _) => null);

/// A read of the same table on a page nobody looks at.
int _hiddenReads = 0;
final _hidden = FutureProvider<int>((ref) async => ++_hiddenReads);

const _table = 'records';

/// A page with the record, and the button that opens its editor.
class _Page extends ConsumerWidget {
  const _Page();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(_record('a'));
    return Scaffold(
      body: AsyncReadBody(
        value: read,
        onRetry: () => ref.invalidate(_record('a')),
        data: (text) => Column(
          children: [
            Text(text),
            TextButton(onPressed: read.isCurrent ? () {} : null, child: const Text('Edit')),
          ],
        ),
      ),
    );
  }
}

/// Whether the button that opens the editor can be pressed.
bool _editable(WidgetTester tester) => tester.widget<TextButton>(find.widgetWithText(TextButton, 'Edit')).enabled;

/// The page showing "old", read once.
Future<WidgetRef> _open(WidgetTester tester) async {
  _asked.clear();
  _hiddenReads = 0;
  late WidgetRef ref;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        invalidationLookupProvider.overrideWithValue(
          (table, {scopes}) => TableInvalidation(table == _table ? [_record, _hidden] : []),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Consumer(
          builder: (context, r, _) {
            ref = r;
            return const _Page();
          },
        ),
      ),
    ),
  );
  _asked.single.complete('old');
  await tester.pump();
  await tester.pump();
  expect(find.text('old'), findsOneWidget);
  expect(_editable(tester), isTrue);
  return ref;
}

/// A form's save that writes [_table]; its answer, once there, is in the list.
List<String?> _save(WidgetRef ref, {Error? refusal}) {
  final answers = <String?>[];
  unawaited(
    guardSave(
      domain: 'test',
      message: 'record save failed',
      saves: SavedTables(ref, const [_table]),
      action: () async {
        if (refusal != null) throw refusal;
      },
      problem: (_) => 'refused',
    ).then(answers.add),
  );
  return answers;
}

/// Lets the save be answered, the reads start and their answers reach the page; a progress line never settles.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
  }
}

void main() {
  testWidgets('a slow read: the edit button rests and the form stays until the new value is there', (tester) async {
    final ref = await _open(tester);
    final closed = _save(ref);
    await _frames(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(_asked, hasLength(2));
    expect(closed, isEmpty);
    expect(find.text('old'), findsOneWidget);
    expect(find.byKey(const ValueKey('read-refreshing')), findsOneWidget);
    expect(_editable(tester), isFalse);

    _asked.last.complete('new');
    await _frames(tester);
    expect(closed, [null]);
    expect(find.text('new'), findsOneWidget);
    expect(find.byKey(const ValueKey('read-refreshing')), findsNothing);
    expect(_editable(tester), isTrue);
  });

  testWidgets('a read slower than two seconds: the form closes, the page goes on resting', (tester) async {
    final ref = await _open(tester);
    final closed = _save(ref);
    await _frames(tester);
    await tester.pump(savedReadsWait + const Duration(milliseconds: 1));
    expect(closed, [null]);
    expect(find.byKey(const ValueKey('read-refreshing')), findsOneWidget);
    expect(_editable(tester), isFalse);

    _asked.last.complete('new');
    await _frames(tester);
    expect(find.text('new'), findsOneWidget);
    expect(_editable(tester), isTrue);
  });

  testWidgets('a failed read: the form closes, the old value cannot be edited until it was read again', (tester) async {
    final ref = await _open(tester);
    final closed = _save(ref);
    await _frames(tester);
    _asked.last.completeError(StateError('no answer'));
    await _frames(tester);
    expect(closed, [null]);
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(_editable(tester), isFalse);

    await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
    await _frames(tester);
    _asked.last.complete('new');
    await _frames(tester);
    expect(find.text('new'), findsOneWidget);
    expect(_editable(tester), isTrue);
  });

  testWidgets('two saves in a row: both wait for the read after the second, and only its value shows', (tester) async {
    final ref = await _open(tester);
    final first = _save(ref);
    await _frames(tester);
    final second = _save(ref);
    await _frames(tester);
    expect(_asked, hasLength(3));

    _asked[1].complete('between');
    await _frames(tester);
    expect(find.text('between'), findsNothing);
    expect(first, isEmpty);
    expect(second, isEmpty);
    expect(_editable(tester), isFalse);

    _asked[2].complete('new');
    await _frames(tester);
    expect(first, [null]);
    expect(second, [null]);
    expect(find.text('new'), findsOneWidget);
    expect(_editable(tester), isTrue);
  });

  testWidgets('a refused save reads nothing again and answers its sentence', (tester) async {
    final ref = await _open(tester);
    final closed = _save(ref, refusal: StateError('no'));
    await _frames(tester);
    expect(closed, ['refused']);
    expect(_asked, hasLength(1));
    expect(_editable(tester), isTrue);
  });

  testWidgets('a read nobody looks at is not waited for, and is read again when somebody does', (tester) async {
    final ref = await _open(tester);
    expect(await ref.read(_hidden.future), 1);
    var done = false;
    unawaited(savedTo(ref, const [_table]).then((_) => done = true));
    await _frames(tester);
    _asked.last.complete('new');
    await _frames(tester);
    expect(done, isTrue);
    expect(_hiddenReads, 1);
    expect(await ref.read(_hidden.future), 2);
  });

  testWidgets('a table no feature names refreshes nothing and ends at once', (tester) async {
    final ref = await _open(tester);
    var done = false;
    unawaited(savedTo(ref, const ['unknown']).then((_) => done = true));
    await _frames(tester);
    expect(done, isTrue);
    expect(_asked, hasLength(1));
  });
}
