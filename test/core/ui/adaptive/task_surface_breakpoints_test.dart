// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5219 -- a nested task at the edges of the window classes: one pixel either side of each first width (600, 840,
// 1200, 1600) puts a short and a standard task in the container of its class, and a window dragged across every
// edge while the task holds a typed draft and a picker is open over it keeps the one task, the picker, the draft and
// the focus; the picker's answer lands in the draft and Escape then asks before the changed task goes.
import 'package:deskilo/core/ui/adaptive/task_surface.dart';
import 'package:deskilo/core/ui/adaptive/window_class.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/core/ui/open_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _sheet = find.byKey(const ValueKey('task-sheet'));
final _dialog = find.byKey(const ValueKey('task-dialog'));
final _panel = find.byKey(const ValueKey('task-side-panel'));
final _name = find.byKey(const ValueKey('name'));
final _picker = find.byKey(const ValueKey('u5219-picker'));

const _height = 900.0;

/// The first width of each class after compact.
const _edges = [
  WindowClass.mediumMinWidth,
  WindowClass.expandedMinWidth,
  WindowClass.largeMinWidth,
  WindowClass.extraLargeMinWidth,
];

void _window(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, _height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The container a task of [size] takes in a window of [width]: a sheet on a phone, a dialog on a tablet, a dialog
/// (short) or a side panel (standard) from expanded on; beside its list a side panel from the tablet on.
Finder _expected(TaskSize size, double width) => switch (WindowClass.ofWidth(width)) {
  WindowClass.compact => _sheet,
  WindowClass.medium => size == TaskSize.beside ? _panel : _dialog,
  _ => size == TaskSize.short ? _dialog : _panel,
};

/// Opens a task of [size] whose form has one field and a button that opens a nested picker; the picker's choice is
/// written into the field.
Future<void> _open(WidgetTester tester, TaskSize size) async {
  final name = TextEditingController();
  addTearDown(name.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showTask<bool>(
              context,
              size: size,
              builder: (_) => AppFormSheet(
                title: 'Nested',
                submitLabel: 'Save',
                onSubmit: () async => null,
                builder: (context, refresh) => [
                  AppTextField(key: const ValueKey('name'), controller: name, label: 'Name'),
                  TextButton(
                    key: const ValueKey('u5219-pick'),
                    onPressed: () async {
                      final chosen = await showAppDialog<String>(
                        context: context,
                        builder: (context) => SimpleDialog(
                          key: const ValueKey('u5219-picker'),
                          children: [
                            SimpleDialogOption(
                              onPressed: () => Navigator.of(context).pop('Ada Lovelace'),
                              child: const Text('Ada Lovelace'),
                            ),
                          ],
                        ),
                      );
                      if (chosen != null) name.text = chosen;
                    },
                    child: const Text('pick'),
                  ),
                ],
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('one pixel either side of each edge', () {
    for (final edge in _edges) {
      for (final width in [edge - 1, edge]) {
        for (final size in [TaskSize.short, TaskSize.standard, TaskSize.beside]) {
          testWidgets('${size.name} at ${width.toInt()}', (tester) async {
            _window(tester, width);
            await _open(tester, size);
            final shown = _expected(size, width);
            for (final container in [_sheet, _dialog, _panel]) {
              expect(container, identical(container, shown) ? findsOneWidget : findsNothing);
            }
            expect(tester.getSize(find.byType(AppFormSheet)).width, lessThanOrEqualTo(width));
          });
        }
      }
    }
  });

  testWidgets('a dirty draft with a picker open over it survives a window dragged across every edge', (tester) async {
    _window(tester, _edges.first - 1);
    await _open(tester, TaskSize.standard);
    await tester.enterText(_name, 'Ad');
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus;
    await tester.tap(find.byKey(const ValueKey('u5219-pick')));
    await tester.pumpAndSettle();
    expect(_picker, findsOneWidget);

    final widths = [for (final edge in _edges) ...[edge, edge - 1, edge]].followedBy([_edges.last + 320]);
    for (final width in [...widths, ...widths.toList().reversed]) {
      _window(tester, width);
      await tester.pumpAndSettle();
      expect(_picker, findsOneWidget, reason: 'the picker at ${width.toInt()}');
      expect(_expected(TaskSize.standard, width), findsOneWidget, reason: 'the task at ${width.toInt()}');
      expect(find.text('Ad'), findsOneWidget, reason: 'the draft at ${width.toInt()}');
    }

    await tester.tap(find.text('Ada Lovelace'));
    await tester.pumpAndSettle();
    expect(_picker, findsNothing);
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus, same(focused));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AppFormSheet), findsOneWidget, reason: 'a changed task asks before it goes');
    expect(find.byType(AlertDialog), findsOneWidget);
  });
}
