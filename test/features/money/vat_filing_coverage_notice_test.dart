// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5116 -- the VAT returns say what the country's return file is in this build and what to do next: a writer tested
// only here says no acceptance is recorded, a country with no writer says where the return goes, and a country with
// no installed module says it is in the catalogue only.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/ui/inline_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Future<void> _pump(WidgetTester tester, String country) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(
    countryCode: country,
    vatRegime: 'vat_registered',
    invoiceLegal: const {'vat_tax_point': 'invoice'},
  );
  await tester.binding.setSurfaceSize(const Size(900, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(money: DemoMoney(), workspace: workspace),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/vat-declarations'));
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: find.byKey(const ValueKey('vat-decl-coverage')), matching: find.byType(Text)))
    .map((t) => t.data ?? '')
    .join(' ');

void main() {
  testWidgets('a French space reads a writer tested here, with no acceptance recorded', (tester) async {
    await _pump(tester, 'FR');
    expect(_text(tester), allOf(contains('test only'), contains('no acceptance'), isNot(contains('vat_filing'))));
  });

  testWidgets('what period and what basis a declaration covers are facts, not errors', (tester) async {
    await _pump(tester, 'FR');
    for (final key in const ['vat-decl-basis', 'vat-decl-period-note']) {
      expect(tester.widget<InlineBanner>(find.byKey(ValueKey(key))).severity, InlineBannerSeverity.info, reason: key);
    }
  });

  testWidgets('an Irish space reads that no module writes its return, and where to file it', (tester) async {
    await _pump(tester, 'IE');
    expect(_text(tester), allOf(contains('unavailable'), contains("authority's own portal")));
  });

  testWidgets('a Belgian space reads that its country is in the catalogue only', (tester) async {
    await _pump(tester, 'BE');
    expect(_text(tester), allOf(contains('catalogue only'), contains('BE')));
  });
}
