// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #934 — the guided repartition proposes shares by subscription
// percentage that add up to the cost exactly, and remembers the rule.
// #4795 — a long task: the cost, the rule and the members in one form, the
// shares as its summary, Book as its confirm button; a missing field or a
// refused rule keeps the page open on what was typed.
import 'package:deskilo/core/ui/adaptive/long_task_page.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/features/money/domain/workspace_status.dart' show RepartitionRule;
import 'package:deskilo/features/money/presentation/screens/repartition_wizard_screen.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

const _book = ValueKey('wizard-book');

/// The rule cannot be saved: nothing is distributed (#1532).
class _RuleRefuses extends DemoMoney {
  @override
  DemoBillingRules get billing => _billing;
  late final _billing = _RuleRefusesBilling(this);
}

class _RuleRefusesBilling extends DemoBillingRules {
  _RuleRefusesBilling(super._m);

  @override
  Future<void> setRepartitionRule(String workspaceId, RepartitionRule rule) {
    throw StateError('the rule could not be saved');
  }
}

Future<void> _pump(WidgetTester tester, DemoMoney money, {Locale? locale}) async {
  await tester.binding.setSurfaceSize(const Size(800, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(ProviderScope(
    overrides: standardTestOverrides(money: money, workspace: FakeWorkspaceRepository.withWorkspace()),
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const RepartitionWizardScreen(),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _typeCost(WidgetTester tester) async {
  await tester.enterText(find.byKey(const ValueKey('wizard-title')), 'Internet');
  await tester.enterText(find.byKey(const ValueKey('wizard-amount')), '100');
  await tester.pump();
}

Future<void> _pressBook(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(_book));
  await tester.tap(find.byKey(_book));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('one page: the cost, the rule (shares by subscription share) and Book; the rule remembered',
      (tester) async {
    final money = DemoMoney();
    await _pump(tester, money);
    expect(find.byType(LongTaskPage), findsOneWidget);
    expect(find.byKey(const ValueKey('wizard-method')), findsOneWidget, reason: 'the rule is on the same page');

    await _typeCost(tester);

    // Every active member gets a share, and the shares add up to 100.00: the summary follows what is typed.
    final total = tester.widget<ListTile>(find.byKey(const ValueKey('wizard-shares-total')));
    expect((total.trailing! as Text).data, contains('100'));

    await _pressBook(tester);

    // #1532 — the cost is actually shared: the rule asserted below is also the default, so it alone could not fail.
    expect(money.repartitions, hasLength(1));
    expect(money.repartitions.single.title, 'Internet');
    expect(money.repartitionRule.method, RepartitionMethod.subscription,
        reason: 'the rule is remembered by default');
  });

  testWidgets('Book with nothing typed names the missing fields and books nothing', (tester) async {
    final money = DemoMoney();
    await _pump(tester, money);
    await _pressBook(tester);

    final l10n = AppLocalizations.of(tester.element(find.byType(LongTaskPage)))!;
    expect(find.text(l10n.fieldProblemRequired), findsOneWidget);
    expect(find.text(l10n.amountFieldRequired), findsOneWidget);
    expect(money.repartitions, isEmpty);
  });

  testWidgets('a refused rule books nothing, says so, and keeps what was typed for another try', (tester) async {
    final money = _RuleRefuses();
    await _pump(tester, money);
    await _typeCost(tester);
    await _pressBook(tester);

    final l10n = AppLocalizations.of(tester.element(find.byType(LongTaskPage)))!;
    expect(find.byKey(const ValueKey('form-sheet-error')), findsOneWidget);
    expect(find.text(l10n.repartitionRuleNotSaved), findsOneWidget);
    expect(money.repartitions, isEmpty);
    expect(find.text('Internet'), findsWidgets, reason: 'the cost stays typed');
    expect(tester.widget<FilledButton>(find.byKey(_book)).onPressed, isNotNull, reason: 'Book can be pressed again');
  });

  testWidgets('#3487 a custom weight typed as 0,5 under a German locale is 0.5', (tester) async {
    final money = DemoMoney();
    await _pump(tester, money, locale: const Locale('de'));
    await _typeCost(tester);

    await tester.tap(find.byKey(const ValueKey('wizard-method')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(RepartitionMethod.custom.name).last);
    await tester.pumpAndSettle();
    final weight = find.byWidgetPredicate((w) =>
        w is AppTextField &&
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('wizard-weight-'));
    expect(weight, findsWidgets);
    final id = (tester.widget<AppTextField>(weight.first).key! as ValueKey<String>)
        .value
        .substring('wizard-weight-'.length);
    await tester.enterText(weight.first, '0,5');
    await tester.pump();

    await _pressBook(tester);
    expect(money.repartitionRule.method, RepartitionMethod.custom);
    expect(money.repartitionRule.weights[id], 0.5);
  });
}
