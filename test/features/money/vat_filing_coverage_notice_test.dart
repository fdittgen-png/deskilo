// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5116 -- the VAT returns say what the country's return file is in this build and what to do next: a return
// the app writes says that no tax office has confirmed one yet, a country whose return it only works out says where to
// fill it in, and a country it writes nothing for says whom to ask.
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
    expect(_text(tester), allOf(contains('the app writes it'), contains('has not confirmed'), isNot(contains('vat_filing'))));
  });

  testWidgets('what period and what basis a declaration covers are facts, not errors', (tester) async {
    await _pump(tester, 'FR');
    for (final key in const ['vat-decl-basis', 'vat-decl-period-note']) {
      expect(tester.widget<InlineBanner>(find.byKey(ValueKey(key))).severity, InlineBannerSeverity.info, reason: key);
    }
  });

  testWidgets('the page says that the app prepares the return and the business files it', (tester) async {
    await _pump(tester, 'FR');
    expect(
      tester.widget<InlineBanner>(find.byKey(const ValueKey('vat-decl-period-note'))).text,
      startsWith('DesKilo prepares the return; the business files it itself.'),
    );
  });

  testWidgets('an Irish space reads that it fills in its return itself, and where', (tester) async {
    await _pump(tester, 'IE');
    expect(_text(tester), allOf(contains('the form of Ireland'), contains("the tax office's own site")));
  });

  testWidgets('a Belgian space reads that the app writes no return, and whom to ask', (tester) async {
    await _pump(tester, 'BE');
    expect(_text(tester), allOf(contains('none for Belgium'), contains('tax adviser')));
  });
}
