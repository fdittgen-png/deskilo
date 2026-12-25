// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3556 (part 2) — My finances: an invoice of business A in euros and one of
// business B in francs are filed in one group of mine; the group narrows
// the lists to them and its header says how many and what they come to,
// one total per currency and no combined figure. An invoice the group names
// that cannot be read now is named, left out of the totals, and can be
// removed. A group is renamed and deleted; a name is used once.
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/demo/data/invoice_group_repository.dart';
import 'package:deskilo/core/ui/form_choice_controls.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/invoice_groups.dart';
import 'package:deskilo/features/money/presentation/screens/my_finances_screen.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/my_finances_screen.dart' show invoice, openMenuOf;

const _home = '11111111-1111-4111-8111-111111111111';

final _overview = FinanceOverview(
  invoices: [
    invoice('a', ws: 'Atelier', total: 12000),
    invoice('b', ws: 'Limmat', total: 8400, currency: 'CHF'),
    invoice('c', ws: 'Quai', total: 3000),
  ],
);

Future<FakeInvoiceGroupRepository> _show(
  WidgetTester tester, {
  FakeInvoiceGroupRepository? groups,
  String? home = _home,
}) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = groups ?? FakeInvoiceGroupRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        auth: FakeAuthRepository.signedIn(),
        accountActivity: FakeAccountActivityRepository()
          ..financeOverview = _overview,
        invoiceGroups: repo,
        homeInstallation: home,
      ),
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MyFinancesScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

/// Taps the chip of [group]: it stands last on a line that scrolls sideways.
Future<void> _choose(WidgetTester tester, String group) async {
  final chip = find.byKey(ValueKey('finances-group-filter-$group'));
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

/// The totals of the chosen group. On a window narrower than a desk they wait until they are asked for, as every amount of
/// the person does there.
Future<String> _totals(WidgetTester tester) async {
  final totals = find.byKey(const ValueKey('finances-group-totals'));
  expect(totals, findsNothing);
  await tester.tap(find.byKey(const ValueKey('finances-group-totals-reveal')));
  await tester.pumpAndSettle();
  return tester.widget<Text>(totals).data!;
}

Future<void> _closeSheet(WidgetTester tester) async {
  await tester.tapAt(const Offset(400, 20));
  await tester.pumpAndSettle();
}

Finder _inHeader(Finder f) => find.descendant(
  of: find.byKey(const ValueKey('finances-group-header')),
  matching: f,
);

/// Counts the deletions asked of the server.
class _CountingGroups extends FakeInvoiceGroupRepository {
  _CountingGroups({super.groups});

  int deletes = 0;

  @override
  Future<void> delete(String groupId) {
    deletes++;
    return super.delete(groupId);
  }
}

/// The ways to ask twice for the deletion before its question is drawn.
final _twice = <String, Future<void> Function(WidgetTester, Finder)>{
  'two activations': (t, button) async {
    final press = t.widget<IconButton>(button).onPressed!;
    press();
    press();
  },
  'a held Enter': (t, button) async {
    Focus.of(t.element(find.descendant(of: button, matching: find.byType(Icon)))).requestFocus();
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.enter);
  },
  'two taps': (t, button) async {
    await t.tap(button);
    await t.tap(button, warnIfMissed: false);
  },
};

void main() {
  for (final MapEntry(key: way, value: ask) in _twice.entries) {
    testWidgets('$way on Delete, one yes: the group is deleted once', (tester) async {
      final repo = _CountingGroups(groups: [const InvoiceGroup(id: 'g1', name: 'Taxes 2026')]);
      await _show(tester, groups: repo);
      Future<void> settle() async {
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      await _choose(tester, 'g1');
      await ask(tester, find.byKey(const ValueKey('finances-group-delete')));
      await settle();
      expect(find.byKey(const ValueKey('finances-group-delete-confirm')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('finances-group-delete-yes')));
      await settle();
      expect(repo.deletes, 1);
    });
  }

  testWidgets('an EUR invoice of A and a CHF invoice of B in one group: two '
      'totals, no combined figure, the lists narrowed to them', (tester) async {
    final repo = await _show(tester);
    expect(
      find.byKey(const ValueKey('finances-group-filter-group-1')),
      findsNothing,
      reason: 'no group yet',
    );

    await openMenuOf(tester, 'a');
    await tester.tap(find.byKey(const ValueKey('finances-group-a')));
    await tester.pumpAndSettle();
    expect(find.text('Groups of INV-a'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('invoice-group-new-name')),
      '  To reimburse ',
    );
    await tester.tap(find.byKey(const ValueKey('invoice-group-create')));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('invoice-group-toggle-group-1'));
    expect(
      tester.widget<AppCheckbox>(toggle).value,
      isTrue,
      reason: 'created and filed in one step',
    );
    await _closeSheet(tester);

    await openMenuOf(tester, 'b');
    await tester.tap(find.byKey(const ValueKey('finances-group-b')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('invoice-group-toggle-group-1')),
    );
    await tester.pumpAndSettle();
    await _closeSheet(tester);
    final stored = (await repo.groups()).single;
    expect(stored.name, 'To reimburse');
    expect(stored.items.map((i) => (i.ref.networkId, i.number)), [
      ('$_home:ws-Atelier', 'INV-a'),
      ('$_home:ws-Limmat', 'INV-b'),
    ]);

    await _choose(tester, 'group-1');
    expect(_inHeader(find.text('2 invoices')), findsOneWidget);
    final totals = await _totals(tester);
    expect(totals.split(' · '), hasLength(2), reason: 'one total per currency');
    expect(
      totals,
      allOf(contains('CHF'), contains('84.00'), contains('120.00')),
    );
    expect(
      totals,
      isNot(contains('204')),
      reason: 'never one figure across currencies',
    );
    expect(find.byKey(const ValueKey('finances-invoice-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('finances-invoice-b')), findsOneWidget);
    expect(find.byKey(const ValueKey('finances-invoice-c')), findsNothing);

    await _choose(tester, 'group-1');
    expect(
      find.byKey(const ValueKey('finances-invoice-c')),
      findsOneWidget,
      reason: 'choosing the group again shows everything',
    );
  });

  testWidgets('on a phone the sheet of the groups stands on the keyboard, once', (tester) async {
    await _show(tester);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    await openMenuOf(tester, 'a');
    await tester.tap(find.byKey(const ValueKey('finances-group-a')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    final above = 844 - 300 - tester.getBottomLeft(find.byKey(const ValueKey('invoice-group-create'))).dy;
    expect(above, inInclusiveRange(0, 48), reason: 'in sight, and the room of the keyboard is left once');
  });

  testWidgets('an invoice that cannot be read now is named, left out of the '
      'totals, and can be removed', (tester) async {
    final repo = FakeInvoiceGroupRepository(
      groups: [
        const InvoiceGroup(
          id: 'g1',
          name: 'Taxes 2026',
          items: [
            InvoiceGroupItem(InvoiceRef('$_home:ws-Atelier', 'a'), 'INV-a'),
            InvoiceGroupItem(
              InvoiceRef('22222222-2222-4222-8222-222222222222:ws-gone', 'x'),
              'F-2025-117',
            ),
          ],
        ),
      ],
    );
    await _show(tester, groups: repo);
    await _choose(tester, 'g1');
    expect(_inHeader(find.text('2 invoices')), findsOneWidget);
    expect(
      _inHeader(
        find.text("1 invoice can't be read now: the totals leave it out."),
      ),
      findsOneWidget,
    );
    expect(
      _inHeader(find.text("F-2025-117 · can't be read now")),
      findsOneWidget,
    );
    expect(await _totals(tester), allOf(contains('120.00'), isNot(contains(' · '))));

    await tester.tap(
      find.byKey(const ValueKey('finances-group-unreadable-remove-0')),
    );
    await tester.pumpAndSettle();
    expect(_inHeader(find.text('1 invoice')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('finances-group-unreadable')),
      findsNothing,
    );
  });

  testWidgets('a group is renamed, a name is used once, and deleting the '
      'group leaves the invoices as they are', (tester) async {
    final repo = FakeInvoiceGroupRepository(
      groups: [
        const InvoiceGroup(
          id: 'g1',
          name: 'Taxes 2026',
          items: [
            InvoiceGroupItem(InvoiceRef('$_home:ws-Atelier', 'a'), 'INV-a'),
          ],
        ),
        const InvoiceGroup(id: 'g2', name: 'To reimburse'),
      ],
    );
    await _show(tester, groups: repo);
    await _choose(tester, 'g1');

    await tester.tap(find.byKey(const ValueKey('finances-group-rename')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('invoice-group-rename-name')),
      'to REIMBURSE',
    );
    await tester.tap(find.byKey(const ValueKey('invoice-group-rename-save')));
    await tester.pumpAndSettle();
    expect(
      find.text('You already have a group with this name.'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('invoice-group-rename-name')),
      'Taxes 2027',
    );
    await tester.tap(find.byKey(const ValueKey('invoice-group-rename-save')));
    await tester.pumpAndSettle();
    expect(_inHeader(find.text('Taxes 2027')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('finances-group-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('finances-group-delete-yes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('finances-group-header')), findsNothing);
    expect(
      find.byKey(const ValueKey('finances-group-filter-g1')),
      findsNothing,
    );
    expect((await repo.groups()).map((g) => g.name), ['To reimburse']);
    expect(find.byKey(const ValueKey('finances-invoice-a')), findsOneWidget);
  });

  testWidgets('an invoice whose installation cannot be told is not offered '
      'for a group', (tester) async {
    await _show(tester, home: null);
    expect(find.byKey(const ValueKey('finances-invoice-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('finances-group-a')), findsNothing);
    expect(
      find.byKey(const ValueKey('finances-more-a')),
      findsNothing,
      reason: 'the group stands behind the three dots: with nothing to offer there are none',
    );
  });
}
