// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4608 -- the supplier form is a task (a sheet on a phone, a dialog on a tablet, a side panel at the desk): a window
// made narrow and wide again while it is open keeps what was typed in it.
import 'package:deskilo/core/demo/data/company_lookup_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/presentation/widgets/suppliers_sheet.dart';
import 'package:deskilo/features/money/providers/company_lookup_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_workspace_context.dart';
import '../../ux/experience_guards.dart';

String _name(WidgetTester tester) => tester
    .widget<TextField>(find.descendant(of: find.byKey(const ValueKey('supplier-name')), matching: find.byType(TextField)))
    .controller!
    .text;

Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  await tester.pumpAndSettle();
}

void main() {
  // whether two fields share a line depends on the width of their labels
  setUpAll(loadRealFonts);

  testWidgets('a name typed at the desk is still in the form after a phone width and back', (tester) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supplierRepositoryProvider.overrideWithValue(FakeSupplierRepository()),
          companyLookupRepositoryProvider.overrideWithValue(FakeCompanyLookupRepository()),
          testSwitchableReadyWorkspaceContext(),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SingleChildScrollView(child: SuppliersView(workspaceId: 'ws'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('supplier-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('supplier-name')), matching: find.byType(TextField)),
      'Matériel Durand',
    );
    await tester.pump();

    double top(String key) => tester.getTopLeft(find.byKey(ValueKey('supplier-$key'))).dy;
    expect(top('postal'), top('city'), reason: 'the postal code and the city share a line at the desk');

    await _resize(tester, const Size(390, 844));
    expect(_name(tester), 'Matériel Durand');
    await _resize(tester, const Size(1440, 900));
    expect(_name(tester), 'Matériel Durand');
    expect(tester.takeException(), isNull);
  });
}
