// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of a file on its page: which are shown first, what each says and opens, that they are read in parts and once
// more after a step, and the two files a person keeps of them.
import 'dart:async';
import 'dart:typed_data';

import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_failure.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/domain/take_on_repository.dart';
import 'package:deskilo/features/take_on/presentation/take_on_problem_text.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart';
import 'take_on_wire.dart';

const _ws = 'ws-1';
const _phone = Size(390, 844);
const _desk = Size(1440, 900);
const _more = ValueKey('take-on-lines-more');
const _saveRefused = ValueKey('take-on-save-refused');
const _saveNumbers = ValueKey('take-on-save-numbers');
const _lost = TakeOnNotReached(TransportFailure('gone'));
final _en = AppLocalizationsEn();

/// The chip of [filter].
ValueKey<String> _chip(TakeOnFilter filter) => ValueKey('take-on-lines-${filter.name}');

/// Three customers of which the last one is refused.
List<TakeOnRow> _three() => [
  customerRow(2, 'Atelier Martin'),
  customerRow(3, 'Café Rose'),
  customerRow(4, 'Studio Nord', other: 2),
];

/// A customer the business has, by its [id].
BillingParty _customer(String id, String company) => BillingParty(
  subjectId: id,
  revision: 1,
  draft: BillingPartyDraft(company: company),
);

/// The app of a person with the rights [held] on the page of the file 'b'. [customers] answers the customers of the
/// business. Answers the router and the files that are saved.
Future<({GoRouter router, List<({String name, Uint8List bytes})> saved})> _pump(
  WidgetTester tester,
  KeptFile server, {
  Size size = _phone,
  Locale? locale,
  Set<WorkspacePermission> held = const {WorkspacePermission.manageBillingCustomers},
  Set<WorkspaceFeature>? features,
  FutureOr<List<BillingParty>> Function()? customers,
  bool settle = true,
}) async {
  final saved = <({String name, Uint8List bytes})>[];
  final router = takeOnRouter(at: Routes.takeOnFile('b'));
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    locale: locale,
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(
        features ?? (WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
      ),
      myPermissionsProvider.overrideWithValue(held),
      takeOnRepositoryProvider.overrideWithValue(server),
      workspaceUnitListProvider(_ws).overrideWith((ref) async => builtInUnits),
      billingCustomersProvider(_ws).overrideWith(
        (ref) async => customers == null
            ? [for (final row in server.rows) _customer('r${row.line}', row.values?['company'] ?? '')]
            : await customers(),
      ),
      workspaceMembersProvider.overrideWith(
        (ref) async => [
          for (final row in server.rows)
            Member(
              id: 'r${row.line}',
              workspaceId: _ws,
              userId: '',
              isAdmin: false,
              isOwner: false,
              status: MemberStatus.active,
              memberNumber: 'C-${row.line}',
            ),
        ],
      ),
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
      typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
        saved.add((name: fileName, bytes: bytes));
        return SavedFile(fileName);
      }),
    ],
  );
  settle ? await tester.pumpAndSettle() : await tester.pump();
  return (router: router, saved: saved);
}

/// Presses [what], a key or a finder, and lets the page come to rest.
Future<void> _press(WidgetTester tester, Object what) async {
  final target = what is Key ? find.byKey(what) : what as Finder;
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Comes back from the record of the customer [id], which is open over the page.
Future<void> _back(WidgetTester tester, GoRouter router, String id) async {
  expect(find.text('customer $id'), findsOneWidget);
  router.pop();
  await tester.pumpAndSettle();
}

/// The words of every choice above the lines; the chosen one with a star.
List<String> _choices(WidgetTester tester) => [
  for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
    '${(chip.label as Text).data}${chip.selected ? '*' : ''}',
];

/// The rows on the page, by their place in the person's own table.
Finder get _lines => find.byWidgetPredicate(
  (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('take-on-line-'),
);

/// The cells of the first sheet of [bytes], row by row.
List<List<String>> _cells(List<int> bytes) => [
  for (final row in readXlsx(bytes).rows) [for (final cell in row.cells.values) cell.text],
];

/// Lets the notices on the page run out.
Future<void> _quiet(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 30));
  await tester.pumpAndSettle();
}

void main() {
  // what is cut or stands past an edge is told by the letters a person sees
  setUpAll(loadRealFonts);

  for (final size in [_phone, _desk]) {
    testWidgets('${size.width}: a file opens with its refused line, and each added one opens its customer', (
      tester,
    ) async {
      final app = await _pump(tester, KeptFile(_three()), size: size);
      expect(_choices(tester), ['All (3)', 'Can be added (2)', 'Refused (1)*']);
      expect(find.text('1004 · Studio Nord'), findsOneWidget);
      expect(find.text('Row 4'), findsOneWidget);
      expect(find.text(_en.takeOnReasonRepeated(_en.takeOnColumnKey, '2')), findsOneWidget);
      expect(_lines, findsOneWidget);

      await _press(tester, _chip(TakeOnFilter.all));
      expect(_lines, findsNWidgets(3));
      expect(find.text('Row 2 · Can be added'), findsOneWidget);

      await _press(tester, const ValueKey('take-on-add'));
      expect(_choices(tester), ['All (3)*', 'Added (2)', 'Refused (1)']);
      await _press(tester, _chip(TakeOnFilter.accepted));
      expect(_lines, findsNWidgets(2));
      for (final (line, name) in [(2, 'Atelier Martin'), (3, 'Café Rose')]) {
        expect(find.text('Row $line · Added'), findsOneWidget);
        await _press(tester, find.text('${1000 + line} · $name'));
        await _back(tester, app.router, 'r$line');
        expect(_choices(tester), ['All (3)', 'Added (2)*', 'Refused (1)'], reason: 'the page stands as it was left');
      }

      await _press(tester, _saveRefused);
      expect(find.textContaining('refused-lines-customers.xlsx'), findsOneWidget, reason: 'it is said');
      await _quiet(tester);
      await _press(tester, _saveNumbers);
      expect(app.saved.map((f) => f.name), ['refused-lines-customers.xlsx', 'old-and-new-numbers-customers.xlsx']);
      final refused = _cells(app.saved.first.bytes).skip(3).toList();
      expect(refused, hasLength(1));
      expect(
        refused.single,
        containsAll(['1004', 'Studio Nord', '4', _en.takeOnReasonRepeated(_en.takeOnColumnKey, '2')]),
      );
      expect(_cells(app.saved.last.bytes).skip(1), [
        ['1002', 'C-2', 'Atelier Martin'],
        ['1003', 'C-3', 'Café Rose'],
      ]);
      expect(find.textContaining('old-and-new-numbers-customers.xlsx'), findsOneWidget, reason: 'it is said');
    });
  }

  testWidgets('the choice the page opens with is seen whole on a phone', (tester) async {
    await _pump(
      tester,
      KeptFile([for (var i = 2; i < 200; i++) customerRow(i, 'Company $i', other: i == 4 ? 2 : null)]),
    );
    final chip = tester.getRect(find.byKey(_chip(TakeOnFilter.refused)));
    expect(chip.right, lessThanOrEqualTo(_phone.width - 16));
    expect(tester.getTopLeft(find.text('customers.xlsx')).dy, greaterThan(0), reason: 'the page itself stands');
  });

  testWidgets('a line says in the words of the forms who is here already, and opens each who has a page', (tester) async {
    final server = KeptFile([
      customerRow(
        2,
        'Müller',
        remarks: const [
          PersonHit(kind: PersonHitKind.customer, id: 'm1', name: 'Miller GmbH', reason: 'vat_id'),
          PersonHit(
            kind: PersonHitKind.customerContact,
            id: 'c1',
            name: 'Con Tact',
            reason: 'phone',
            strength: PersonHitStrength.couldBe,
            of: 'Dupont',
            ofId: 'm2',
          ),
          PersonHit(kind: PersonHitKind.teacher, id: 't1', name: 'Tea Cher', reason: 'name', strength: PersonHitStrength.nameOnly),
          PersonHit(kind: PersonHitKind.customer, id: 'm3', name: '', reason: 'email'),
        ],
      ),
      customerRow(3, 'Café Rose'),
    ]);
    final app = await _pump(tester, server);
    expect(_choices(tester), ['All (2)*', 'Can be added (2)', 'With a note (1)']);
    expect(find.text('Probably the same'), findsNWidgets(2));
    expect(find.text('Could be the same'), findsOneWidget);
    // a name alone is a quiet line without a question, and a teacher has no page
    expect(find.text('Tea Cher is here already: teaches here'), findsOneWidget);
    expect(find.byKey(const ValueKey('take-on-remark-2-2')), findsNothing);
    for (final (text, id) in [
      ('Miller GmbH is here already: customer', 'm1'),
      ('Con Tact is here already: contact at Dupont', 'm2'),
      ('Same e-mail address as one that is there already', 'm3'),
    ]) {
      await _press(tester, find.text(text));
      await _back(tester, app.router, id);
    }
    await _press(tester, _chip(TakeOnFilter.remarked));
    expect(_lines, findsOneWidget);
  });

  testWidgets('10,000 lines are read a hundred at a time, and the file holds every refused one', (tester) async {
    final server = KeptFile([
      for (var i = 0; i < 10000; i++) customerRow(i + 2, 'Company $i', other: i < 4000 ? 1 : null),
    ]);
    final app = await _pump(tester, server);
    expect(_choices(tester), ['All (10,000)', 'Can be added (6,000)', 'Refused (4,000)*']);
    expect(server.asked, [(TakeOnFilter.refused, 0, 100)]);

    await tester.scrollUntilVisible(find.byKey(_more), 2000, scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const ValueKey('take-on-line-101')), findsOneWidget);
    await _press(tester, _more);
    expect(server.asked.skip(1), [(TakeOnFilter.refused, 101, 100)]);
    await tester.scrollUntilVisible(find.byKey(_more), 2000, scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const ValueKey('take-on-line-201')), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(_saveRefused), -4000, scrollable: find.byType(Scrollable).first);
    await _press(tester, _saveRefused);
    expect(_cells(app.saved.single.bytes).skip(3), hasLength(4000));
    expect(server.asked, hasLength(2), reason: 'the file is read on its own');
  });

  testWidgets('a part that cannot be read says so in its place, and the lines before it stay', (tester) async {
    final server = KeptFile([for (var i = 0; i < 150; i++) customerRow(i + 2, 'Company $i')])..partFails = _lost;
    await _pump(tester, server);
    const retry = ValueKey('take-on-lines-retry');
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    server.partFails = null;
    await _press(tester, retry);
    expect(find.text('Row 2 · Can be added'), findsOneWidget);

    server.partFails = _lost;
    await tester.scrollUntilVisible(find.byKey(_more), 2000, scrollable: find.byType(Scrollable).first);
    await _press(tester, _more);
    expect(find.byKey(retry), findsOneWidget);
    expect(find.byKey(const ValueKey('take-on-line-101')), findsOneWidget);
    server.partFails = null;
    await _press(tester, retry);
    await tester.scrollUntilVisible(
      find.text('Row 151 · Can be added'),
      2000,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(_more), findsNothing);
    expect(server.asked.skip(2), [(TakeOnFilter.all, 101, 100), (TakeOnFilter.all, 101, 100)]);
  });

  testWidgets('a file whose lines or numbers cannot be read is not saved, and the next try can succeed', (
    tester,
  ) async {
    var refused = true;
    final server = KeptFile([customerRow(2, 'Atelier Martin', recordId: 'r2'), customerRow(4, 'Studio Nord', other: 2)])
      ..allFails = const TakeOnNotAllowed();
    final app = await _pump(
      tester,
      server,
      customers: () => refused ? throw const TransportFailure('gone') : [_customer('r2', 'Atelier Martin')],
    );
    String said(TakeOnFailure failure) => takeOnFailureText(_en, failure, (n) => '$n');
    await _press(tester, _saveRefused);
    expect(find.text(said(const TakeOnNotAllowed())), findsOneWidget);
    server.allFails = _lost;
    await _quiet(tester);
    await _press(tester, _saveRefused);
    expect(find.text(said(_lost)), findsOneWidget);

    server.allFails = null;
    await _quiet(tester);
    await _press(tester, _saveNumbers);
    expect(find.text(said(_lost)), findsOneWidget);
    expect(app.saved, isEmpty);

    refused = false;
    await _quiet(tester);
    await _press(tester, _saveNumbers);
    expect(_cells(app.saved.single.bytes).last, ['1002', 'C-2', 'Atelier Martin']);
  });

  testWidgets('after the days that are kept the number, the result and the record stand', (tester) async {
    final server = KeptFile([
      const TakeOnRow(line: 2, key: '1002', verdict: TakeOnVerdict.accepted, recordId: 'r2'),
      const TakeOnRow(line: 3, key: '1003', verdict: TakeOnVerdict.known, recordId: 'r3'),
    ], emptiedAt: DateTime.utc(2026, 12, 24));
    await _pump(tester, server);
    expect(find.text(_en.takeOnValuesGoneNote), findsOneWidget);
    expect(_choices(tester), ['All (2)*', 'Added (1)', 'Already there (1)']);
    expect(find.text('Row 3 · Already there'), findsOneWidget);
    await _press(tester, find.text('1002'));
    expect(find.text('customer r2'), findsOneWidget);
  });

  testWidgets('the lines stand while a step runs and are read once when it has ended', (tester) async {
    final server = KeptFile(_three())..gate = Completer<void>();
    await _pump(tester, server, settle: false);
    await tester.pump(const Duration(seconds: 1));
    expect(server.asked, isEmpty, reason: 'nothing is known before the first check has ended');
    server.gate!.complete();
    server.gate = null;
    await tester.pumpAndSettle();
    expect(server.asked, hasLength(1));

    await _press(tester, _chip(TakeOnFilter.accepted));
    server.gate = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('take-on-add')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Row 2 · Can be added'), findsOneWidget);
    expect(server.asked, hasLength(2));
    server.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Row 2 · Added'), findsOneWidget);
    expect(server.asked.skip(2), [(TakeOnFilter.accepted, 0, 100)]);
  });

  for (final (what, kind, held) in [
    ('without the right to its kind', TakeOnKind.customers, {WorkspacePermission.manageStock}),
    ('of a kind this build does not know', null, {WorkspacePermission.manageBillingCustomers}),
  ]) {
    testWidgets('a file $what shows its lines without a way to a record', (tester) async {
      const remark = [PersonHit(kind: PersonHitKind.customer, id: 'm1', name: 'Miller GmbH', reason: 'name')];
      final server = KeptFile([customerRow(2, 'Atelier Martin', recordId: 'r2', remarks: remark)], kind: kind);
      await _pump(tester, server, held: held);
      await _press(tester, find.text('Row 2 · Added'));
      await _press(tester, find.text('Miller GmbH is here already: customer'));
      expect(find.textContaining('customer r'), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a number of notes that cannot be counted leaves the choice out', (tester) async {
    const remark = [PersonHit(kind: PersonHitKind.customer, id: 'm1', name: 'Miller GmbH', reason: 'name')];
    await _pump(tester, KeptFile([customerRow(2, 'Atelier Martin', remarks: remark)])..uncounted = true);
    expect(_choices(tester), ['All (1)*', 'Can be added (1)']);
  });

  testWidgets('while the app is being filmed the lines keep the names of people to themselves', (tester) async {
    const remark = [PersonHit(kind: PersonHitKind.customer, id: 'm1', name: 'Miller GmbH', reason: 'phone')];
    final server = KeptFile([..._three().take(2), customerRow(4, 'Studio Nord', other: 2, remarks: remark)]);
    await _pump(tester, server, features: WorkspaceFeature.values.toSet());
    expect(find.textContaining('Miller'), findsNothing);
    expect(find.text('Same telephone number as one that is there already'), findsOneWidget);
    expect(find.text('1004'), findsOneWidget);
    expect(find.textContaining('Studio Nord'), findsNothing);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('${locale.languageCode}: nothing is cut at 390, and Tab reaches each thing once', (tester) async {
      final semantics = tester.ensureSemantics();
      const alike = [
        PersonHit(kind: PersonHitKind.customer, id: 'r2', name: 'Atelier Martin und Söhne für Möbel', reason: 'legal_id'),
        PersonHit(kind: PersonHitKind.teacher, id: 'none', name: '', reason: 'vat_id'),
      ];
      final server = KeptFile([
        customerRow(2, 'Atelier Martin und Söhne für Möbel und Ausstattung', recordId: 'r2', remarks: alike),
        customerRow(4, 'Studio Nord', other: 2),
      ]);
      await _pump(tester, server, locale: locale);
      for (final filter in [TakeOnFilter.refused, TakeOnFilter.all]) {
        await _press(tester, _chip(filter));
        expect(guardProblems(tester, width: 390), isEmpty);
        final cut = <String>[];
        expect(cutInformationProblems(details: cut), isEmpty, reason: '$cut');
        expect(await keyboardProblems(tester), isEmpty);
      }
      semantics.dispose();
    });
  }
}
