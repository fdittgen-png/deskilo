// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4722 -- a dialog, a sheet or a picker opens once, however it is asked again:
// a double tap, a double click on the web, a held Enter, or an opener that reads
// before it shows. A different modal asked from inside an open one (a confirm
// inside a form) still opens, and a modal that closed, or failed to open, can be
// opened again.
import 'dart:async';

import 'package:deskilo/core/ui/app_sheet.dart';
import 'package:deskilo/core/ui/open_modal.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A page with one button that runs [onPressed] with the button's own context.
Widget _page(void Function(BuildContext context) onPressed, {bool autofocus = false}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => FilledButton(
          key: const ValueKey('opener'),
          autofocus: autofocus,
          onPressed: () => onPressed(context),
          child: const Text('Open'),
        ),
      ),
    ),
  ),
);

Widget _dialog(String title) => AlertDialog(
  title: Text(title),
  actions: [
    Builder(
      builder: (context) => TextButton(
        key: ValueKey('$title-close'),
        onPressed: () => Navigator.of(context).pop('closed'),
        child: const Text('Close'),
      ),
    ),
  ],
);

void main() {
  testWidgets('a double tap opens the dialog once, and the first tap alone hears its answer', (tester) async {
    final answers = <Future<String?>>[];
    await tester.pumpWidget(
      _page((context) => answers.add(showAppDialog<String>(context: context, builder: (_) => _dialog('room')))),
    );
    // both presses reach the button before the dialog's barrier is drawn, as a quick double tap does
    final press = tester.widget<FilledButton>(find.byKey(const ValueKey('opener'))).onPressed!;
    press();
    press();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(answers, hasLength(2));
    await tester.tap(find.byKey(const ValueKey('room-close')));
    await tester.pumpAndSettle();
    expect(await answers[0], 'closed');
    // the second tap hears null: a caller that writes after a yes would otherwise write twice for one yes
    expect(await answers[1], isNull);
  });

  testWidgets('a double click of a mouse on the web opens the dialog once', (tester) async {
    var asked = 0;
    await tester.pumpWidget(
      _page((context) {
        asked++;
        unawaited(showAppDialog<void>(context: context, builder: (_) => _dialog('room')));
      }),
    );
    final at = tester.getCenter(find.byKey(const ValueKey('opener')));
    for (var i = 0; i < 2; i++) {
      final mouse = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
      await mouse.up();
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();
    expect(asked, greaterThanOrEqualTo(1));
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('a held Enter on the opener opens the dialog once', (tester) async {
    var asked = 0;
    await tester.pumpWidget(
      _page((context) {
        asked++;
        unawaited(showAppDialog<void>(context: context, builder: (_) => _dialog('room')));
      }, autofocus: true),
    );
    await tester.pump();
    // the opener has the focus: Enter presses it, and the key's repeats press it again before the dialog takes the focus
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(asked, greaterThanOrEqualTo(1));
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('a confirm asked from inside an open form opens on top of it', (tester) async {
    await tester.pumpWidget(
      _page(
        (context) => unawaited(
          showAppDialog<void>(
            context: context,
            builder: (_) => AlertDialog(
              title: const Text('form'),
              actions: [
                Builder(
                  builder: (inner) => TextButton(
                    key: const ValueKey('form-confirm'),
                    onPressed: () => unawaited(showAppDialog<void>(context: inner, builder: (_) => _dialog('confirm'))),
                    child: const Text('Delete'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('opener')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('form-confirm')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNWidgets(2));
    expect(find.text('confirm'), findsOneWidget);
  });

  testWidgets('a dialog that closed opens again; one that failed to open frees its identity', (tester) async {
    await tester.pumpWidget(
      _page((context) => unawaited(showAppDialog<void>(context: context, builder: (_) => _dialog('room')))),
    );
    await tester.tap(find.byKey(const ValueKey('opener')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('room-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.byKey(const ValueKey('opener')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    final context = tester.element(find.text('room'));
    Object? caught;
    await tester.runAsync(() async {
      try {
        await openModal<void>(context, () => Future<void>.error(StateError('no room')), id: 'x');
      } on StateError catch (e) {
        caught = e;
      }
    });
    expect(caught, isA<StateError>());
    // its identity was freed: the same id opens again
    var ran = false;
    await tester.runAsync(() async {
      await openModal<void>(context, () async => ran = true, id: 'x');
    });
    expect(ran, isTrue);
  });

  testWidgets('an opener that asks for itself before its first await opens once', (tester) async {
    await tester.pumpWidget(_page((_) {}));
    final context = tester.element(find.text('Open'));
    var opened = 0;
    String? inner = 'unset';
    Future<String?> open() async {
      opened++;
      // guarded, so a gate that records too late fails the count instead of recursing for ever
      if (opened < 3) inner = await openModal<String>(context, open, id: 'self');
      return 'answer';
    }

    expect(await openModal<String>(context, open, id: 'self'), 'answer');
    expect(opened, 1);
    expect(inner, isNull);
  });

  testWidgets('an opener that throws before it returns frees its identity', (tester) async {
    await tester.pumpWidget(_page((_) {}));
    final context = tester.element(find.text('Open'));
    expect(() => openModal<void>(context, () => throw StateError('no room'), id: 'y'), throwsStateError);
    expect(await openModal<bool>(context, () async => true, id: 'y'), isTrue);
  });

  testWidgets('a repeat hears null when the modal closes, a failure included', (
    tester,
  ) async {
    await tester.pumpWidget(_page((_) {}));
    final context = tester.element(find.text('Open'));
    for (final fails in [false, true]) {
      final modal = Completer<String?>();
      Future<String?> ask() => openModal<String>(context, () => modal.future, id: 'z');
      final first = ask();
      var heard = false;
      final second = ask().then((answer) {
        heard = true;
        return answer;
      });
      await tester.pump();
      expect(heard, isFalse);
      if (fails) {
        final failure = expectLater(first, throwsStateError);
        modal.completeError(StateError('no room'));
        await failure;
      } else {
        modal.complete('yes');
        expect(await first, 'yes');
      }
      expect(await second, isNull);
    }
  });

  testWidgets('an opener that reads before it shows, tapped twice, shows one sheet (a class room)', (tester) async {
    final read = Completer<void>();
    var reads = 0;
    await tester.pumpWidget(
      _page((context) async {
        reads++;
        await read.future; // the room's places, read before the sheet
        if (!context.mounted) return;
        await showAppSheet<void>(context: context, builder: (_) => const SizedBox(height: 200, child: Text('room sheet')));
      }),
    );
    await tester.tap(find.byKey(const ValueKey('opener')));
    await tester.tap(find.byKey(const ValueKey('opener')));
    read.complete();
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.text('room sheet'), findsOneWidget);
  });

  testWidgets('an explicit id opens once across openers', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              for (final k in ['a', 'b'])
                Builder(
                  builder: (context) => TextButton(
                    key: ValueKey(k),
                    onPressed: () => unawaited(
                      showAppDialog<void>(context: context, id: 'record-1', builder: (_) => _dialog('record')),
                    ),
                    child: Text(k),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    // two openers of the same record, pressed before either dialog is drawn
    tester.widget<TextButton>(find.byKey(const ValueKey('a'))).onPressed!();
    tester.widget<TextButton>(find.byKey(const ValueKey('b'))).onPressed!();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });
}
