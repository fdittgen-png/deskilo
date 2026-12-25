// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A file is taken back on its page: the menu, the question, how far it is, what is in the way, and the end.
import 'dart:async';

import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/take_on/application/take_on_hand_over.dart';
import 'package:deskilo/features/take_on/application/take_on_run.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_in_use.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/presentation/take_on_take_back.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'take_on_wire.dart';

const _ws = 'ws-1';
const _phone = Size(390, 844);
const _desk = Size(1440, 900);
const _more = ValueKey('take-on-more');
const _back = ValueKey('take-on-take-back');
const _yes = ValueKey('take-on-take-back-yes');
const _no = ValueKey('take-on-take-back-no');
const _goOn = ValueKey('take-on-go-on');
const _list = ValueKey('take-on-in-use');
final _en = AppLocalizationsEn();

/// A server that sees something use the lines [appears] once the first part was taken back.
class _Meanwhile extends TakeOnWire {
  _Meanwhile(this.kept, this.appears) : super(records: kept);

  final KeptRecords kept;
  final Map<String, Set<TakeOnUse>> appears;

  @override
  Future<TakeOnTakenBack> undo(String workspaceId, String batchId) async {
    final answer = await super.undo(workspaceId, batchId);
    kept.used.addAll(appears);
    return answer;
  }
}

/// Hands [file] over and, with [add], adds its records. In real time: the server waits a moment before it answers.
Future<String> _brought(WidgetTester tester, TakeOnWire server, TakeOnFile file, {bool add = true}) async {
  final id = await tester.runAsync(() async {
    final id = await TakeOnHandOver(server).handOver(_ws, file);
    if (!add) return id;
    final run = TakeOnRun(server, _ws);
    await run.open((await server.batches(_ws)).firstWhere((b) => b.id == id));
    await run.add();
    return id;
  });
  server.calls.clear();
  return id!;
}

/// The page of the file [id] for whoever holds [held]. Answers how often the suppliers were read, by a list that is
/// looked at all the time.
Future<int Function()> _pump(
  WidgetTester tester,
  TakeOnWire server,
  KeptRecords records,
  String id, {
  Size size = _phone,
  Set<WorkspacePermission> held = const {WorkspacePermission.managePurchases},
}) async {
  var reads = 0;
  await pumpApp(
    tester,
    null,
    router: takeOnRouter(at: Routes.takeOnFile(id)),
    size: size,
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(held),
      takeOnRepositoryProvider.overrideWithValue(server),
      suppliersProvider(_ws).overrideWith((ref) async {
        reads++;
        return [
          for (final MapEntry(:key, value: id) in records.ids.entries)
            if (records.standing.contains(id)) Supplier(id: id, number: '', name: 'Supplier ${key.substring(1)}'),
        ];
      }),
    ],
  );
  final container = ProviderScope.containerOf(tester.element(find.byType(Navigator).first));
  addTearDown(container.listen(suppliersProvider(_ws), (_, _) {}).close);
  await tester.pumpAndSettle();
  return () => reads;
}

Future<void> _press(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

/// Opens the menu, asks to take the file back and presses [answer] in the question.
Future<void> _takeBack(WidgetTester tester, {Key answer = _yes}) async {
  await _press(tester, _more);
  await _press(tester, _back);
  await _press(tester, answer);
}

/// Every text below [key].
List<String?> _said(WidgetTester tester, [Key key = const ValueKey('take-on-standing')]) => [
  for (final text in find.descendant(of: find.byKey(key), matching: find.byType(Text)).evaluate())
    (text.widget as Text).data,
];

void main() {
  late KeptRecords records;

  setUp(() => records = KeptRecords());

  for (final size in [_phone, _desk]) {
    testWidgets('${size.width}: a supplier with a purchase document keeps the file; without it all are archived', (
      tester,
    ) async {
      final server = TakeOnWire(records: records);
      final id = await _brought(tester, server, suppliersFile(450));
      records.used['S431'] = {TakeOnUse.purchase};
      final reads = await _pump(tester, server, records, id, size: size);

      await _press(tester, _more);
      expect(find.text('Take this file back'), findsOneWidget);
      await _press(tester, _back);
      expect(
        find.text(
          'The 450 suppliers of this file go to the archive. Nothing is deleted, and the same file can bring them back.',
        ),
        findsOneWidget,
      );
      await _press(tester, _no);
      expect(server.calls, isNot(contains('undo')), reason: 'nothing happens before the person says so');

      await _takeBack(tester);
      expect(_said(tester), [
        '450 suppliers were added.',
        'Show the suppliers',
        _en.takeOnSaveNumbers,
      ], reason: 'it stands as before');
      expect(_said(tester, _list), ['Nothing was taken back: 1 supplier is in use.']);
      expect(_said(tester, const ValueKey('take-on-in-use-432')), [
        'S431 · Supplier 431',
        'Row 432 · has a purchase document',
      ]);
      expect(find.text(_en.takeOnInUseAdvice), findsOneWidget);
      expect((records.takenBack.length, records.standing.length), (0, 450));

      await _press(tester, const ValueKey('take-on-in-use-432'));
      expect(find.text('supplier ${records.ids['S431']}'), findsOneWidget, reason: 'the line opens the record');
      GoRouter.of(tester.element(find.textContaining('supplier record'))).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('take-on-in-use-432')), findsOneWidget, reason: 'the page stands as it was');

      records.used.clear();
      server.calls.clear();
      final before = reads();
      await _takeBack(tester);
      expect(server.calls, ['undo', 'undo', 'undo']);
      expect(records.standing, isEmpty);
      expect(_said(tester), [
        startsWith('Taken back on '),
        '450 suppliers are in the archive. The same file can be brought again.',
        'Choose the file again',
      ]);
      expect(find.byKey(_list), findsNothing);
      expect(find.byKey(_more), findsNothing, reason: 'nothing is left to take back');
      expect(reads(), before + 1, reason: 'the list of the suppliers is read again');
    });
  }

  for (final answerOnly in [true, false]) {
    testWidgets('the connection is lost after 200, and Go on ends it: only the answer = $answerOnly', (tester) async {
      final server = TakeOnWire(records: records, answerOnly: answerOnly);
      final id = await _brought(tester, server, suppliersFile(450));
      await _pump(tester, server, records, id);
      server.calls.clear();
      server.losesAt = {2};
      await _takeBack(tester);
      expect(_said(tester), ['Taking back stopped at 200 of 450 suppliers', _en.takeOnTakingBackNothingLost, 'Go on']);

      server.losesAt = {};
      await _press(tester, _goOn);
      expect(_said(tester).first, startsWith('Taken back on '));
      expect((records.takenBack.length, records.takenBack.toSet().length), (450, 450), reason: 'none is back twice');
    });
  }

  testWidgets('a use that appears halfway: the page says how many are back and what is in the way', (tester) async {
    final server = _Meanwhile(records, {
      'S300': {TakeOnUse.payment, TakeOnUse.unknown},
    });
    final id = await _brought(tester, server, suppliersFile(450));
    await _pump(tester, server, records, id);
    await _takeBack(tester);
    expect(_said(tester), ['Taking back stopped at 200 of 450 suppliers', 'Go on']);
    expect(_said(tester, _list), ['This is in the way: 1 supplier is in use.']);
    expect(find.text('Added (250)'), findsOneWidget, reason: 'what is left still stands in the business');
    expect(
      _said(tester, const ValueKey('take-on-in-use-301')).last,
      'Row 301 · has a payment, is used elsewhere in the business',
    );

    server.appears.clear();
    records.used.clear();
    server.calls.clear();
    await _press(tester, _goOn);
    expect(server.calls, everyElement('undo'), reason: 'the open lines are not checked again meanwhile');
    expect(records.standing, isEmpty);
    expect(find.byKey(_list), findsNothing);
  });

  testWidgets('it says how far it is, and goes on when the page is left', (tester) async {
    final server = TakeOnWire(records: records);
    final id = await _brought(tester, server, suppliersFile(450));
    final reads = await _pump(tester, server, records, id);
    final gate = server.gate = Completer<void>();
    await _press(tester, _more);
    await _press(tester, _back);
    await tester.tap(find.byKey(_yes));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_said(tester), ['Taking back: 0 of 450 suppliers']);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.tap(find.byKey(_more), warnIfMissed: false);
    await tester.pump();
    expect(find.byKey(_back), findsNothing, reason: 'the menu waits');

    GoRouter.of(tester.element(find.byKey(_more))).go(Routes.moneyCustomers);
    await tester.pumpAndSettle();
    expect(find.byKey(_more), findsNothing);
    server.gate = null;
    final before = reads();
    gate.complete();
    await tester.pumpAndSettle();
    expect(records.standing, isEmpty);
    expect(reads(), before + 1, reason: 'the list of the suppliers is read again');
  });

  testWidgets('of more than 200 records in use the list names the first ones and says so', (tester) async {
    final server = TakeOnWire(records: records);
    final id = await _brought(tester, server, suppliersFile(450));
    for (var i = 1; i <= 340; i++) {
      records.used['S$i'] = {TakeOnUse.project};
    }
    await _pump(tester, server, records, id, size: const Size(1440, 20000));
    await _takeBack(tester);
    expect(_said(tester, _list), ['Nothing was taken back: 340 suppliers are in use.']);
    expect(find.text('This list shows the first 200 of 340.'), findsOneWidget);
    expect(find.byKey(const ValueKey('take-on-in-use-201')), findsOneWidget);
    expect(find.byKey(const ValueKey('take-on-in-use-202')), findsNothing);
  });

  testWidgets('after it the same file is a new bringing, and the same suppliers are active again', (tester) async {
    final server = TakeOnWire(records: records);
    final id = await _brought(tester, server, suppliersFile(3));
    await _pump(tester, server, records, id);
    await _takeBack(tester);
    expect(records.standing, isEmpty);
    final ids = {...records.ids};

    // the picker is looked at with the page of the kinds: here the same file is handed over as it does
    await tester.pumpWidget(const SizedBox());
    final again = (await tester.runAsync(() => TakeOnHandOver(server).handOver(_ws, suppliersFile(3))))!;
    expect(again, id, reason: 'the same file goes on under its own name');
    await _pump(tester, server, records, again);
    expect(_said(tester), ['3 suppliers can be added', 'Nothing has been written yet.', 'Add 3 suppliers']);
    await _press(tester, const ValueKey('take-on-add'));
    expect(records.standing, ids.values.toSet());
    expect(records.ids, ids, reason: 'no second record of the same supplier');
  });

  testWidgets('a file that was only checked has no such entry', (tester) async {
    final server = TakeOnWire(records: records);
    final id = await _brought(tester, server, suppliersFile(3), add: false);
    await _pump(tester, server, records, id);
    expect(find.byKey(const ValueKey('take-on-add')), findsOneWidget);
    expect(find.byKey(_more), findsNothing);
  });

  testWidgets('a person who may not bring suppliers has no such entry', (tester) async {
    final server = TakeOnWire(records: records);
    final id = await _brought(tester, server, suppliersFile(3));
    await _pump(tester, server, records, id, held: const {WorkspacePermission.manageBillingCustomers});
    expect(_said(tester).first, '3 suppliers were added.');
    expect(find.byKey(_more), findsNothing);
  });

  testWidgets('the keyboard alone takes a file back, and Escape leaves the question', (tester) async {
    final server = TakeOnWire(records: records);
    final id = await _brought(tester, server, suppliersFile(3));
    await _pump(tester, server, records, id, size: _desk);

    /// Presses Tab until the focus stands on or in the widget with [key].
    Future<void> tabTo(Key key) async {
      for (var i = 0; i < 40; i++) {
        final at = FocusManager.instance.primaryFocus?.context;
        var there = at?.widget.key == key;
        at?.visitAncestorElements((e) => !(there = there || e.widget.key == key));
        if (there) return;
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      fail('the keyboard does not reach $key');
    }

    Future<void> ask() async {
      await tabTo(_more);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tabTo(_back);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(_yes), findsOneWidget);
    }

    await ask();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect((find.byKey(_yes).evaluate().length, records.standing.length), (0, 3));

    await ask();
    await tabTo(_yes);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(records.standing, isEmpty);
  });

  test('every use has its sentence, and an unknown one the sentence of another use', () {
    final said = {for (final use in TakeOnUse.values) use: _en.takeOnUsedBy(use.name)};
    expect(said[TakeOnUse.unknown], said[TakeOnUse.other]);
    expect(said.values.toSet(), hasLength(TakeOnUse.values.length - 1));
  });

  for (final (kind, says) in const [
    (TakeOnKind.customers, 'The 1,180 customers of this file go to the archive.'),
    (TakeOnKind.suppliers, 'The 1,180 suppliers of this file go to the archive.'),
    (TakeOnKind.items, 'The 1,180 items of this file are switched off.'),
    (TakeOnKind.stock, 'The 1,180 quantities of this file leave the shelves again, each by a movement of its own.'),
  ]) {
    testWidgets('the question says what happens to the records: ${kind.name}', (tester) async {
      await pumpApp(tester, TakeOnBackDialog(kind: kind, written: 1180), size: _phone);
      expect(find.textContaining(says), findsOneWidget);
      expect(find.text('Take back'), findsOneWidget);
    });
  }
}
