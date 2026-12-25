// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of one file: it checks by itself, adds when the person says so, goes on after a lost connection and after the
// page was left, and says where a file stands in every state.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/files/file_picker.dart';
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/take_on/application/take_on_hand_over.dart';
import 'package:deskilo/features/take_on/application/take_on_run.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_failure.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/presentation/take_on_keep_file.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_file_drop.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'take_on_wire.dart';

const _ws = 'ws-1';
const _phone = Size(390, 844);
const _desk = Size(1440, 900);
const _add = ValueKey('take-on-add');
const _goOn = ValueKey('take-on-go-on');
const _again = ValueKey('take-on-choose-again');
const _show = ValueKey('take-on-show');
final _en = AppLocalizationsEn();

/// Three customers, the third under the number of the first.
final _three = utf8.encode(
  '${_en.takeOnColumnKey};${_en.exportColumnNameCompany}\n1001;Atelier Martin\n1002;Café Rose\n1001;Studio Nord\n',
);

/// A server whose list says what a case needs it to say.
class _Listed extends TakeOnWire {
  _Listed(this.listed);

  List<TakeOnBatch> listed;

  @override
  Future<List<TakeOnBatch>> batches(String workspaceId) async => listed;

  /// What a check answers, or null for a call that is never answered.
  TakeOnStanding? answer;

  @override
  Future<TakeOnStanding> check(String workspaceId, String batchId) async {
    calls.add('check');
    if (refuses case final refused?) throw refused;
    return answer ?? await Completer<TakeOnStanding>().future;
  }
}

/// The file 'b' of [kind] in [state] with [counts].
TakeOnBatch _file(
  TakeOnState state,
  TakeOnCounts counts, {
  TakeOnKind? kind = TakeOnKind.customers,
  int? waiting,
  DateTime? emptiedAt,
}) => TakeOnBatch(
  id: 'b',
  kind: kind,
  fileName: 'customers.xlsx',
  state: state,
  counts: counts,
  waiting: waiting,
  emptiedAt: emptiedAt,
  broughtAt: DateTime.utc(2026, 12, 20, 9),
);

/// What the server answers about [batch] with [written] lines written and [toWrite] waiting.
TakeOnStanding _answer(TakeOnBatch batch, {int written = 0, int toWrite = 0}) => TakeOnStanding(
  batchId: batch.id,
  kind: batch.kind,
  fileName: batch.fileName,
  state: batch.state,
  counts: batch.counts,
  left: batch.counts.open,
  toWrite: toWrite,
  written: written,
);

/// The app of a person with the right for customers alone, at [at]. Answers its router and how often the customers were
/// read, by a list that is looked at all the time.
Future<({GoRouter router, int Function() reads})> _pump(
  WidgetTester tester,
  TakeOnWire server, {
  String at = Routes.takeOn,
  Size size = _phone,
  bool settle = true,
}) async {
  var reads = 0;
  final router = takeOnRouter(at: at);
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue({WorkspacePermission.manageBillingCustomers}),
      takeOnRepositoryProvider.overrideWithValue(server),
      workspaceUnitListProvider(_ws).overrideWith((ref) async => builtInUnits),
      billingCustomersProvider(_ws).overrideWith((ref) async {
        reads++;
        return const <BillingParty>[];
      }),
      filePickerProvider.overrideWithValue((_) async => FakeDroppedFile('customers.csv', bytes: _three)),
    ],
  );
  final container = ProviderScope.containerOf(tester.element(find.byType(Navigator).first));
  addTearDown(container.listen(billingCustomersProvider(_ws), (_, _) {}).close);
  settle ? await tester.pumpAndSettle() : await tester.pump();
  return (router: router, reads: () => reads);
}

Future<void> _press(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

/// Hands a file of [rows] customers over and answers its id. In real time: the server waits a moment before it answers.
Future<String> _handed(WidgetTester tester, TakeOnWire server, int rows) async =>
    (await tester.runAsync(() => TakeOnHandOver(server).handOver(_ws, customersFile(rows))))!;

/// Every text of the card on top of the page, but for the files to keep: they are looked at with the lines
/// (take_on_lines_test.dart).
List<String?> _said(WidgetTester tester) {
  final keep = find.descendant(of: find.byType(TakeOnKeepButtons), matching: find.byType(Text)).evaluate().toSet();
  return [
    for (final text in find
        .descendant(of: find.byKey(const ValueKey('take-on-standing')), matching: find.byType(Text))
        .evaluate())
      if (!keep.contains(text)) (text.widget as Text).data,
  ];
}

void main() {
  for (final size in [_phone, _desk]) {
    testWidgets('${size.width}: a file is checked by itself, and its two good lines are added on a press', (
      tester,
    ) async {
      final server = TakeOnWire();
      final app = await _pump(tester, server, size: size);
      await _press(tester, const ValueKey('take-on-choose-customers'));
      await tester.tap(find.text('Check 3 lines'));
      await tester.pumpAndSettle();

      // the help symbol leads to the section about files, not to the one about all lists
      expect(tester.widget<HelpDot>(find.byType(HelpDot)).anchor, MoneyHelpAnchor.moneyFromFile);
      expect(find.text('customers.csv'), findsOneWidget);
      expect(_said(tester), [
        '2 customers can be added',
        '1 line is refused. Nothing has been written yet.',
        'Add 2 customers',
      ]);
      expect(server.calls, isNot(contains('apply')), reason: 'nothing is written before the person says so');
      expect(await server.records(_ws), [null, null]);
      final before = app.reads();

      await _press(tester, _add);
      expect(_said(tester), ['2 customers were added.', '1 refused', 'Show the customers']);
      expect((await server.records(_ws)).nonNulls, hasLength(2));
      expect(app.reads(), before + 1, reason: 'the list of the customers is read again');

      await _press(tester, _show);
      expect(find.text('the customers'), findsOneWidget);
    });
  }

  for (final answerOnly in [true, false]) {
    final how = answerOnly ? 'the answer is lost' : 'the call never arrives';

    testWidgets('the connection is lost while a file is checked, and Go on ends it: $how', (tester) async {
      final server = TakeOnWire(losesAt: {3}, answerOnly: answerOnly);
      final id = await _handed(tester, server, 450);
      await _pump(tester, server, at: Routes.takeOnFile(id));
      expect(_said(tester), ['Checking stopped at 201 of 450 lines', _en.takeOnNothingLost, 'Go on']);

      await _press(tester, _goOn);
      expect(_said(tester).first, '449 customers can be added');
      expect(server.calls, isNot(contains('apply')));
    });

    testWidgets('the connection is lost while records are added, and Go on adds none twice: $how', (tester) async {
      final server = TakeOnWire(losesAt: {6}, answerOnly: answerOnly);
      final id = await _handed(tester, server, 450);
      await _pump(tester, server, at: Routes.takeOnFile(id));
      await _press(tester, _add);
      expect(_said(tester), ['Adding stopped at 200 of 449 customers', _en.takeOnNothingLost, 'Go on']);
      final before = (await server.records(_ws)).nonNulls.toList();
      expect(before, hasLength(answerOnly ? 400 : 200));

      await _press(tester, _goOn);
      expect(_said(tester).first, '449 customers were added.');
      final after = await server.records(_ws);
      expect(after.take(before.length), before);
      expect(after.nonNulls.toSet(), hasLength(449));
    });
  }

  testWidgets('the page is left while it adds and opened again: it shows where it stands', (tester) async {
    final server = TakeOnWire();
    final id = await _handed(tester, server, 450);
    final app = await _pump(tester, server);
    await _press(tester, ValueKey('take-on-file-$id'));
    server.gate = Completer();
    await tester.tap(find.byKey(_add));
    await tester.pump();
    await tester.pump();
    expect(_said(tester), ['Adding 0 of 449 customers']);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0);

    app.router.pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('take-on-file-page')), findsNothing);
    unawaited(app.router.push(Routes.takeOnFile(id)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_said(tester), ['Adding 0 of 449 customers']);

    server.gate!.complete();
    await tester.pumpAndSettle();
    expect(_said(tester).first, '449 customers were added.');
    expect(server.most, 1, reason: 'one call at a time');
    expect(server.calls.where((c) => c == 'apply'), hasLength(3));
  });

  testWidgets('in a new app a file whose adding stopped says what waits before the server answers', (tester) async {
    final server = TakeOnWire();
    final id = await _handed(tester, server, 981);
    await tester.runAsync(() async {
      final early = TakeOnRun(server, _ws);
      await early.open((await server.batches(_ws)).single);
      server.losesAt = {server.calls.length + 3};
      await early.add();
    });
    expect((await server.batches(_ws)).single.waiting, 380);

    server.gate = Completer();
    await _pump(tester, server, at: Routes.takeOnFile(id), settle: false);
    await tester.pump();
    await tester.pump();
    expect(_said(tester), ['Adding stopped, 380 lines still wait', 'Go on']);
    server.gate!.complete();
    await tester.pumpAndSettle();
    expect(_said(tester), ['Adding stopped at 600 of 980 customers', 'Go on']);
    await _press(tester, _goOn);
    expect(_said(tester).first, '980 customers were added.');
    expect((await server.records(_ws)).toSet(), hasLength(980));
  });

  const counts = TakeOnCounts(rows: 1200, accepted: 1180, refused: 15, known: 5);
  final state = <(String, TakeOnBatch, TakeOnStanding? Function(TakeOnBatch), TakeOnFailure?, List<String>)>[
    (
      'checking',
      _file(TakeOnState.staged, const TakeOnCounts(rows: 1200, accepted: 400)),
      (_) => null,
      null,
      ['Checking 400 of 1,200 lines'],
    ),
    (
      'checked, with refused and known lines',
      _file(TakeOnState.staged, counts),
      (b) => _answer(b, toWrite: 1180),
      null,
      [
        '1,180 customers can be added',
        '15 lines are refused, 5 customers are there already. Nothing has been written yet.',
        'Add 1,180 customers',
      ],
    ),
    (
      'checked, and nothing can be added',
      _file(TakeOnState.staged, const TakeOnCounts(rows: 3, refused: 3)),
      _answer,
      null,
      ['Nothing of this file can be added', '3 lines are refused. Nothing has been written yet.'],
    ),
    (
      'opening stock, checked',
      _file(TakeOnState.staged, const TakeOnCounts(rows: 2, accepted: 2), kind: TakeOnKind.stock),
      (b) => _answer(b, toWrite: 2),
      null,
      ['2 items can be put in stock', 'Nothing has been written yet.', 'Put 2 items in stock'],
    ),
    (
      'opening stock, added',
      _file(TakeOnState.applied, const TakeOnCounts(rows: 2, accepted: 2), kind: TakeOnKind.stock),
      (b) => _answer(b, written: 2),
      null,
      ['2 items are now in stock.', 'Show the stock'],
    ),
    (
      'added',
      _file(TakeOnState.applied, counts),
      (b) => _answer(b, written: 1180),
      null,
      ['1,180 customers were added.', '15 refused, 5 were there already', 'Show the customers'],
    ),
    (
      'taken back',
      _file(TakeOnState.undone, counts),
      (_) => null,
      null,
      ['Taken back', _en.takeOnTakenBackAgain, 'Choose the file again'],
    ),
    ('taking back stopped', _file(TakeOnState.undoing, counts), (_) => null, null, [
      'Taking back stopped at 0 of 1,180 customers',
      'Go on',
    ]),
    (
      'the values are gone and lines are open',
      _file(TakeOnState.staged, const TakeOnCounts(rows: 1200, accepted: 400), emptiedAt: DateTime(2027)),
      (_) => null,
      const TakeOnRefused(TakeOnRefusal.batchValuesGone),
      [_en.takeOnFileValuesGone, 'Choose the file again'],
    ),
    (
      'the server is not making progress',
      _file(TakeOnState.staged, const TakeOnCounts(rows: 1200, accepted: 400)),
      _answer,
      null,
      ['Checking stopped at 400 of 1,200 lines', _en.takeOnNeverDone(800, '800'), 'Go on'],
    ),
    (
      'the right was taken away meanwhile',
      _file(TakeOnState.staged, const TakeOnCounts(rows: 1200, accepted: 400)),
      (_) => null,
      const TakeOnNotAllowed(),
      ['Checking stopped at 400 of 1,200 lines', _en.refusalPermission],
    ),
    ('a state of a later version', _file(TakeOnState.unknown, counts), (_) => null, null, [_en.takeOnResultUnknown]),
  ];
  for (final (name, batch, answer, refused, said) in state) {
    testWidgets('it says where a file stands: $name', (tester) async {
      final server = _Listed([batch])
        ..answer = answer(batch)
        ..refuses = refused;
      await _pump(tester, server, at: Routes.takeOnFile('b'));
      expect(_said(tester), said);
      expect(server.calls, isNot(contains('apply')));
    });
  }

  for (final same in [true, false]) {
    testWidgets('chosen again, ${same ? 'the same file goes on here' : 'another file opens its own page'}', (
      tester,
    ) async {
      // the id the twin gives the first file it takes in
      const taken = '00000000-0000-4000-8000-000000000001';
      TakeOnBatch file(String id, {String name = 'customers.csv', int accepted = 0, DateTime? emptiedAt}) =>
          TakeOnBatch(
            id: id,
            kind: TakeOnKind.customers,
            fileName: name,
            state: TakeOnState.staged,
            counts: TakeOnCounts(rows: 3, accepted: accepted, refused: 1),
            emptiedAt: emptiedAt,
            broughtAt: DateTime.utc(2026, 12, 21),
          );
      final gone = file(same ? taken : 'b', name: 'old.csv', emptiedAt: DateTime(2027));
      final kept = file(taken, accepted: 2);
      final server = _Listed([gone])..refuses = const TakeOnRefused(TakeOnRefusal.batchValuesGone);
      await _pump(tester, server, at: Routes.takeOnFile(gone.id));
      await _press(tester, _again);
      server
        ..refuses = null
        ..listed = [kept, if (!same) gone]
        ..answer = _answer(kept, toWrite: 2);
      await tester.tap(find.text('Check 3 lines'));
      await tester.pumpAndSettle();
      expect(server.calls.where((c) => c == 'stage'), hasLength(1));
      expect(_said(tester).first, '2 customers can be added');
      expect(find.text('customers.csv'), findsOneWidget);
    });
  }

  testWidgets('a file that is not in the list of the business is the page that is not found', (tester) async {
    await _pump(tester, TakeOnWire(), at: Routes.takeOnFile('elsewhere'));
    expect(find.text('no such file'), findsOneWidget);
  });

  testWidgets('a list that cannot be read is no missing file: it is read again', (tester) async {
    final server = _Unread([_file(TakeOnState.applied, counts)])..answer = null;
    await _pump(tester, server, at: Routes.takeOnFile('b'));
    expect(find.text('no such file'), findsNothing);
    server.fails = false;
    await _press(tester, const ValueKey('inline-banner-action'));
    expect(_said(tester).first, '1,180 customers were added.');
  });
}

/// A server whose list is not reached at first.
class _Unread extends _Listed {
  _Unread(super.listed);

  bool fails = true;

  @override
  Future<List<TakeOnBatch>> batches(String workspaceId) =>
      fails ? Future.error(const TakeOnNotReached(TransportFailure('gone'))) : super.batches(workspaceId);
}
