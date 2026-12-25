// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The amounts of a project follow the currency of the business and are added exactly: what a form takes, what an entry
// says and what the page adds up.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/projects/domain/project_amount.dart';
import 'package:deskilo/features/projects/domain/project_rules.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

Future<void> _type(WidgetTester tester, String field, String text) => tester.enterText(
  find.descendant(of: find.byKey(ValueKey('project-field-$field')), matching: find.byType(TextField)),
  text,
);

/// The page of the project over [entries], in [currency].
Future<FakeProjectDoor> _page(WidgetTester tester, String currency, {List<Map<String, Object?>> entries = const []}) async {
  final door = FakeProjectDoor(entries: [...entries]);
  await pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1', currency: currency);
  return door;
}

void main() {
  for (final (currency, wrong, right, words) in const [
    ('JPY', '80.5', '80', 'Enter a positive whole amount'),
    ('EUR', '80.555', '80.55', 'Enter a positive amount with at most 2 decimals'),
    ('TND', '80.5555', '80.555', 'Enter a positive amount with at most 3 decimals'),
  ]) {
    testWidgets('a price in $currency takes the decimals of the currency', (tester) async {
      final door = await _page(tester, currency);
      await tester.tap(find.byKey(const ValueKey('project-add-sale')));
      await settle(tester);
      await _type(tester, 'label', 'Hosting');
      await _type(tester, 'sell', wrong);
      await tester.tap(find.byKey(const ValueKey('project-editor-save')));
      await settle(tester);
      expect(find.text(words), findsOneWidget);
      expect(door.callsOf('add'), isEmpty);

      await _type(tester, 'sell', right);
      await tester.tap(find.byKey(const ValueKey('project-editor-save')));
      await settle(tester);
      expect(door.callsOf('add').single.$2['sell'], right, reason: 'an amount travels as text');
    });
  }

  testWidgets('a dinar shows its three decimals on the entry and in the total', (tester) async {
    await _page(tester, 'TND', entries: [entry('s-1', 'Sale', sell: 80.555), entry('s-2', 'Sale', sell: 0.005)]);
    expect(find.textContaining('80.555'), findsOneWidget);
    expect(find.textContaining('80.560'), findsOneWidget);
  });

  testWidgets('0.1 and 0.2 are 0.30', (tester) async {
    await _page(tester, 'EUR', entries: [entry('s-1', 'Sale', sell: 0.1), entry('s-2', 'Sale', sell: 0.2)]);
    expect(find.textContaining('€0.30'), findsOneWidget);
  });

  testWidgets('the sum of 200 entries is the sum of the cents they show', (tester) async {
    // ten minutes at 80.00 are 13.33 each; unrounded, 200 of them would read 2,666.67
    await _page(tester, 'EUR', entries: [for (var i = 0; i < 200; i++) entry('t-$i', 'Time', minutes: 10)]);
    expect(find.textContaining('€2,666.00'), findsOneWidget);
  });

  test('an hour costs what its invoice says: the hours rounded to six decimals first, then the amount', () {
    String cost(String hourly, int minutes) => '${projectTimeAmount(ExactDecimal.parse(hourly), minutes, 2)}';
    // unrounded hours would make 50.025, 60.025 and 7.505 of these three, a cent more than the invoice
    expect(cost('60.03', 50), '50.02');
    expect(cost('72.03', 50), '60.02');
    expect(cost('90.06', 5), '7.50');
    expect(cost('80.05', 60), '80.05');
    expect(cost('80.00', 90), '120.00');
  });

  test('the invoice draft of the Demo comes to what the project shows', () async {
    final container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()))
      ..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    final w = (await container.read(currentWorkspaceProvider.future))!.id;
    final members = await container.read(workspaceMembersProvider.future);
    final door = container.read(projectCommandProvider);
    await door(w, 'create', {
      'id': 'p-1', 'title': 'Website', 'category': '', 'category_id': null,
      'customer': members.firstWhere((m) => m.status == MemberStatus.active && !m.isKiosk).id,
      'starts': '2026-11-01', 'ends': null, 'hours': null, 'budget': null,
    });
    for (final (id, minutes, sell) in const [('t-1', 50, '60.03'), ('t-2', 50, '72.03'), ('t-3', 5, '90.06')]) {
      await door(w, 'add', {
        'id': id, 'project': 'p-1', 'kind': 'Time', 'label': id, 'day': '2026-11-10', 'minutes': minutes, 'sell': sell,
      });
    }
    container.listen(projectBookProvider(w), (_, _) {});
    final entries = (await container.read(projectBookProvider(w).future)).entriesOf('p-1');
    final draft = await door(w, 'invoice', {'project': 'p-1', 'request_id': 'r-1'});
    final commands = container.read(standaloneInvoiceCommandsProvider);
    final preview = await commands.preview(
      workspaceId: w,
      draftId: draft['draft_id']! as String,
      revision: draft['revision']! as int,
    );
    expect(preview.missing, isEmpty);
    final net = preview.vatTotals.fold<int>(0, (sum, v) => sum + v.netCents);
    expect(net, 11754);
    expect(projectAmountUnits(projectNetSales(entries, 2), 2).toInt(), net);
  });

  testWidgets('the total of three times is the sum of what they show', (tester) async {
    await _page(tester, 'EUR', entries: [
      entry('t-1', 'Time', minutes: 50, sell: 60.03),
      entry('t-2', 'Time', minutes: 50, sell: 72.03),
      entry('t-3', 'Time', minutes: 5, sell: 90.06),
    ]);
    for (final shown in ['€50.02', '€60.02', '€7.50', '€117.54']) {
      expect(find.textContaining(shown), findsOneWidget, reason: shown);
    }
  });

  testWidgets('a yen amount from before with a decimal is shown whole, in the entry and in the total', (tester) async {
    await _page(tester, 'JPY', entries: [entry('s-1', 'Sale', sell: 80.5), entry('s-2', 'Sale', sell: 20)]);
    expect(find.textContaining('80.5 JPY'), findsOneWidget);
    expect(find.textContaining('100.5 JPY'), findsOneWidget);
  });
}
