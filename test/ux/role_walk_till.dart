// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The few surfaces of the till: a category of what it sells and a receipt put right.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';

import 'role_walk_kit.dart';

const Walker _walker = (persona: DemoPersona.owner, space: 'pezenas', signedIn: true);

/// Every category of the till.
Future<List<String>> _categories(RoleApp app) async => [
  for (final c in await app.app.read(tillDrawerPortProvider).tillCategories(app.workspace.id)) '${c.code} ${c.name}',
];

/// Every receipt with its number.
Future<List<String>> _receipts(RoleApp app) async => [
  for (final r in (await app.app.read(counterBookPortProvider).book(app.workspace.id)).receipts) '${r.id} ${r.number}',
];

/// What the role walks.
final tillWalks = [
  SurfaceWalk(
    'a category sold today',
    row: 'lib/features/money/presentation/till_drawer/till_categories_screen.dart::_showTillCategorySheet::showAppFormSheet>-',
    page: '/till/categories',
    taps: const ['till-category-row-coffee'],
    facts: (app) async => [
      (await app.app.read(tillDrawerPortProvider).tillCategories(app.workspace.id)).firstWhere((c) => c.code == 'coffee').name,
    ],
    last: 'till-category-save',
    leave: 'form-sheet-cancel',
    type: const {'till-category-name': 'Not kept'},
    store: _categories,
  ),
  SurfaceWalk(
    'an issued receipt',
    row: 'lib/features/money/presentation/counter_receipt_view.dart::showCounterReceiptSheet::showAppSheet>_CounterReceiptSheet',
    page: '/till/receipts',
    taps: const ['counter-receipt-demo-receipt-baskets'],
    facts: (app) async {
      final book = await app.app.read(counterBookPortProvider).book(app.workspace.id);
      final sale = book.receipts.firstWhere((r) => r.id == 'demo-receipt-baskets');
      return [sale.number, sale.lines.first.label, grouped(sale.totalMinor)];
    },
    last: 'counter-receipt-share',
    leave: 'back',
    store: _receipts,
  ),
  SurfaceWalk(
    'a receipt put right',
    row: 'lib/features/money/presentation/counter_receipt_sheets.dart::showCounterCorrectSheet::showAppFormSheet>-',
    page: '/till/receipts',
    taps: const ['counter-correct-demo-receipt-baskets'],
    facts: (app) async {
      final book = await app.app.read(counterBookPortProvider).book(app.workspace.id);
      final sale = book.receipts.firstWhere((r) => r.id == 'demo-receipt-baskets');
      return [sale.number, sale.lines.first.label];
    },
    last: 'counter-correct-submit',
    leave: 'form-sheet-cancel',
    store: _receipts,
  ),
];

/// Declares the tests of the role. They run from the test file of the same name, because the coverage test reads the table
/// above and a test file must not import another one.
void walkTill() => walkRole(
  'till',
  _walker,
  tillWalks,
  writes: const [
    SurfaceWrite(
      'a category added is the same from the master data',
      page: '/till/categories',
      open: ['till-category-add'],
      type: {'till-category-name': 'Librairie'},
      save: 'till-category-save',
      store: _categories,
      listed: ['Librairie'],
      secondPage: '/settings/master-data',
      reopen: ['master-data-card-tillCategories', 'till-category-row-{id}'],
      detail: ['Librairie'],
    ),
  ],
);
