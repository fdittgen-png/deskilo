// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the declarations for a business in sales-tax mode, and the files it saves: shared by the tests of the worksheet.
import 'dart:async';
import 'dart:typed_data';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/sales_tax_repository.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/money/domain/till_sales_left_out.dart';
import 'package:deskilo/features/money/providers/sales_tax_providers.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart' show tillSalesLeftOutReaderProvider;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

/// The installed snapshot plus a US gate row in sales-tax mode.
TaxReferenceSet withUsGate(TaxReferenceSet base) => TaxReferenceSet([
  ...base.rows,
  const TaxReferenceRow(
    country: 'US',
    key: 'gate',
    validFrom: '1900-01-01',
    value: IssuingGateValue(
      supported: true,
      currency: 'USD',
      taxSystem: salesTaxSystem,
    ),
    source: 'test',
    confirmed: false,
  ),
], origin: base.origin);

/// A till that sold nothing.
class _NothingSold implements TillSalesLeftOutReader {
  const _NothingSold();

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async => const [];
}

/// Opens the declarations of a business of [country], [width] wide, and answers the files saved from there. [till] counts
/// what its till sold; where null it sold nothing. [regime] is what it says about VAT. [features] are switched on or off beside those it has.
Future<List<({String name, Uint8List bytes})>> openSalesTaxPage(
  WidgetTester tester, {
  required String country,
  required String currency,
  required FakeSalesTaxRepository sales,
  TillSalesLeftOutReader? till,
  double width = 900,
  String regime = 'vat_registered',
  Map<String, Object?> features = const {},
}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(
    countryCode: country,
    currencyCode: currency,
    vatRegime: regime,
    featureFlags: {...workspace.workspaces[0].featureFlags, ...features},
  );
  final saved = <({String name, Uint8List bytes})>[];
  await tester.binding.setSurfaceSize(Size(width, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      // a read that failed waits for the person, not for a timer
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(
          money: DemoMoney(),
          workspace: workspace,
        ),
        salesTaxRepositoryProvider.overrideWithValue(sales),
        tillSalesLeftOutReaderProvider.overrideWithValue(till ?? const _NothingSold()),
        typedFileSaverProvider.overrideWithValue(({
          required bytes,
          required fileName,
        }) async {
          saved.add((name: fileName, bytes: bytes));
          return SavedFile(fileName);
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/vat-declarations'));
  await tester.pumpAndSettle();
  return saved;
}
