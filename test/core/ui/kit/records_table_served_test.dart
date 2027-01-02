// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A records table whose rows a server holds, on a phone and at a desk: what the person asks for goes out as one question, the rows and
// the numbers are the server's, and the next part is read near the end, by a button, and again after it failed.
import 'package:deskilo/core/storage/prefs_stores.dart';
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/pump_app.dart';

final _en = lookupAppLocalizations(const Locale('en'));
Finder _k(String key) => find.byKey(ValueKey(key));

/// A table over what [served] and [rows] say now; [asked] keeps the questions, [more] counts the parts asked for.
class _Host extends StatefulWidget {
  const _Host({super.key});

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  List<int> rows = [for (var i = 1; i <= 4; i++) i];
  int matched = 4;
  Map<String, int> counts = const {'odd': 1900, 'none': 0};
  Map<String, int> totals = const {'EUR': 5000, 'USD': 700};
  bool narrowed = false, asking = false, reading = false, failed = false, hasMore = false;

  final List<RecordsQuery> asked = [];
  int more = 0;

  void show(VoidCallback change) => setState(change);

  @override
  Widget build(BuildContext context) => RecordsTable<int>(
    tableId: 'served',
    rows: rows,
    keyOf: (r) => '$r',
    onRetry: () {},
    columnStore: const PrefsStringStore('records_columns_served'),
    served: RecordsServed(
      onQuery: asked.add,
      matched: matched,
      counts: counts,
      totals: totals,
      narrowed: narrowed,
      asking: asking,
      more: hasMore ? RecordsMore(onMore: () => more++, reading: reading, failed: failed) : null,
    ),
    columns: [
      RecordColumn(id: 'name', label: 'Name', hideable: false, sortKey: sortedByServer, cell: (_, r) => Text('row $r')),
      RecordColumn(id: 'note', label: 'Note', cell: (_, _) => const Text('-')),
    ],
    searchText: (r) => 'row $r',
    nameOf: (r) => 'row $r',
    chips: [
      RecordChip(id: 'odd', label: 'Odd', keeps: (_) => true),
      RecordChip(id: 'none', label: 'Gone', keeps: (_) => true),
    ],
    amountOf: (r) => (currency: 'EUR', minor: r),
    formatAmount: (currency, minor) => '$minor $currency',
    onOpen: (_) {},
    cardBuilder: (_, r) => Card(child: SizedBox(height: 90, child: Text('card $r'))),
    empty: const Text('Nothing yet', key: ValueKey('records-empty')),
  );
}

Future<_HostState> _open(WidgetTester tester, Size size) async {
  SharedPreferences.setMockInitialValues({});
  final key = GlobalKey<_HostState>();
  await pumpApp(tester, Scaffold(body: _Host(key: key)), size: size);
  await tester.pump();
  return key.currentState!;
}

/// Changes what the server says, and draws it.
Future<void> _says(WidgetTester tester, _HostState host, VoidCallback change) async {
  host.show(change);
  await tester.pump();
  await tester.pump();
}

void main() {
  for (final (name, size, shown) in const [('at a desk', Size(1200, 800), 'row'), ('on a phone', Size(390, 800), 'card')]) {
    group('$name:', () {
      testWidgets('the rows stand as they come, and the numbers are those of all', (tester) async {
        final host = await _open(tester, size);
        await _says(tester, host, () => host
          ..rows = [3, 1, 2]
          ..matched = 2000
          ..hasMore = true);
        final tops = [for (final r in [3, 1, 2]) tester.getTopLeft(find.text('$shown $r')).dy];
        expect(tops, [...tops]..sort(), reason: 'the table sorts nothing itself');
        expect(find.textContaining('1900'), findsOneWidget, reason: 'the chip counts what is not loaded too');
        expect(find.textContaining('5000 EUR'), findsOneWidget);
        expect(find.textContaining('700 USD'), findsOneWidget, reason: 'each currency for itself');
        expect(find.textContaining(_en.recordsPartOf(3, 2000)), findsOneWidget);
      });

      testWidgets('a typed text is asked when the person stops typing, a chip at once and with the text', (tester) async {
        final host = await _open(tester, size);
        final field = find.byType(TextField);
        await tester.enterText(field, 'a');
        await tester.pump(const Duration(milliseconds: 200));
        await tester.enterText(field, 'ad');
        await tester.pump(const Duration(milliseconds: 200));
        expect(host.asked, isEmpty);
        await tester.pump(const Duration(milliseconds: 150));
        expect(host.asked.map((q) => q.text), ['ad']);
        await tester.enterText(field, 'ada');
        await tester.tap(find.textContaining('Odd'));
        await tester.pump();
        expect((host.asked.last.text, host.asked.last.chip), ('ada', 'odd'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(host.asked, hasLength(2), reason: 'the text went out with the chip');
        expect(find.text('$shown 2'), findsOneWidget, reason: 'the rows stay until the answer');
      });

      testWidgets('while the next answer is under way the rows stay under a quiet sign', (tester) async {
        final host = await _open(tester, size);
        expect(_k('records-asking'), findsNothing);
        await _says(tester, host, () => host.asking = true);
        expect(_k('records-asking'), findsOneWidget);
        expect(find.text('$shown 1'), findsOneWidget);
      });

      testWidgets('an answer without a row under a filter says so, and keeps the filter; only then is it not "nothing yet"', (tester) async {
        final host = await _open(tester, size);
        await _says(tester, host, () => host
          ..rows = []
          ..matched = 0
          ..narrowed = true);
        expect(_k('records-none-found'), findsOneWidget);
        expect(_k('records-empty'), findsNothing);
        expect(find.textContaining('Odd'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        await _says(tester, host, () => host.narrowed = false);
        expect(_k('records-empty'), findsOneWidget);
      });

      testWidgets('the next part is read near the end, once, and by the button; one that failed waits for the person', (tester) async {
        final host = await _open(tester, size);
        await _says(tester, host, () => host
          ..rows = [for (var i = 1; i <= 60; i++) i]
          ..matched = 90
          ..hasMore = true);
        expect(host.more, 0, reason: 'the end is far');
        await tester.drag(find.text('$shown 3'), const Offset(0, -20000));
        await tester.pump();
        expect(host.more, greaterThan(0));
        await _says(tester, host, () => host.reading = true);
        final asked = host.more;
        await tester.drag(find.byType(Scrollable).last, const Offset(0, 60));
        await tester.pump();
        expect(host.more, asked, reason: 'it is under way');
        await _says(tester, host, () => host
          ..reading = false
          ..failed = true);
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -20000));
        await tester.pump();
        expect(host.more, asked, reason: 'nobody asks a server in trouble again and again');
        expect(_k('records-more-failed'), findsOneWidget);
        expect(find.text('$shown 60'), findsOneWidget, reason: 'the rows stay');
        await tester.ensureVisible(_k('records-more'));
        await tester.pump();
        await tester.tap(_k('records-more'));
        expect(host.more, asked + 1);
      });
    });
  }

  testWidgets('the head of a column the server sorts asks, and turns; another has nothing to press', (tester) async {
    final host = await _open(tester, const Size(1200, 800));
    await tester.tap(find.text('NAME'));
    await tester.pump();
    await tester.tap(find.text('NAME'));
    await tester.pump();
    expect([for (final q in host.asked) (q.sortColumn, q.ascending)], [('name', true), ('name', false)]);
    await tester.tap(find.text('NOTE'), warnIfMissed: false);
    await tester.pump();
    expect(host.asked, hasLength(2));
  });

  testWidgets('the button under the rows is reached and pressed with the keyboard, and has its name', (tester) async {
    final semantics = tester.ensureSemantics();
    final host = await _open(tester, const Size(1200, 800));
    await _says(tester, host, () => host
      ..hasMore = true
      ..asking = true);
    expect(tester.getSemantics(_k('records-more')), isSemantics(label: _en.recordsMore, isButton: true, isFocusable: true));
    for (var i = 0; i < 40 && !_focused(tester); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(_focused(tester), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(host.more, 1);
    semantics.dispose();
  });
}

/// Whether the button under the rows has the focus.
bool _focused(WidgetTester tester) => Focus.of(tester.element(find.text(_en.recordsMore))).hasPrimaryFocus;
