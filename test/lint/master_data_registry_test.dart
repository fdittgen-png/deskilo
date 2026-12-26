// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4485 -- master data lives on the Master data page (docs/AGENT_RULES.md
// "Master data lives on the Master data page"): every screen that edits a
// kind of master data -- a list a picker reads, or a list the business is
// configured with -- has a card in the page's registry
// (lib/app/master_data/master_data_kinds.dart), and every card names one of
// those screens. The route table has no class for "master-data editor", so
// the editors are named here; a new one joins this list and gets its card in
// the same pull request.
import 'package:deskilo/app/master_data/master_data_kinds.dart';
import 'package:deskilo/app/route_access.dart';
import 'package:deskilo/app/route_classes.dart';
import 'package:flutter_test/flutter_test.dart';

/// The screens that edit master data, and what each one edits.
const Map<String, String> _masterDataEditors = {
  '/settings/units': '#4442 the units of measure and their conversions',
  '/vat': 'the VAT rates',
  '/till/reasons': '#4514 the cash reasons of the tills',
  '/till/categories': '#4530 the categories the till groups its keys under',
  '/stock/items': '#4299 the item registry',
  '/stock/groups': '#4361 the item groups',
  '/services': 'the services the business sells',
  '/stock/places': '#4299 the stock places',
  '/till/drawer': '#4367 the tills (and, from each, its layout)',
  '/settings/devices': '#4466 the till boards connected to the business',
  '/money/suppliers': '#3070 the suppliers',
  '/money/customers': '#4164 the billing customers',
  '/money/customer-groups': 'the groups the billing customers are sorted into',
  '/money/delivery-charges': 'the freight, packing and handling a quote or an order can carry',
  '/money/bank-accounts': '#4496 the bank accounts statements are imported into',
  '/money/expense-categories': '#4512 the categories an expense or a receipt is filed under',
  '/money/payment-term-profiles': '#4522 when invoices and bills fall due',
  '/settings/number-sequences': '#4996 how each journal numbers its documents',
  '/money/service-categories': '#4529 the categories the services are listed under',
  '/money/accounting-export-profiles': '#4532 the numbers an accountant\'s file needs, kept per issuer',
  '/money/vat-filing-profiles': '#4533 who files the VAT returns, dated per country',
  '/settings/retention-policies': '#4534 the periods personal data is kept for, each with its basis',
  '/settings/data-stores': '#4534 where personal data is kept, for what purpose, under which policy',
  '/money/supplier-contact-roles': '#4518 the roles of a supplier\'s contacts',
  '/sessions/rooms': '#3630 the rooms sessions are given in',
  '/sessions/products': '#3633 the passes and memberships that pay for the sessions',
  '/sessions/practitioners': '#3630 who gives the sessions, and the services each gives',
  '/sessions/timetable': '#3631 the weekly classes and the sessions they make',
  '/settings/sites': '#945 the sites',
  '/billing': '#4653 the day packages, the carnets and the fee bands',
  '/money/accounting/chart': '#4645 #4653 the chart of accounts of each site',
  '/money/space-rental': '#4690 what renting out each office or level costs',
  '/money/catalogue': '#4718 every membership, pass and single use the business sells',
};

void main() {
  final cards = {for (final k in MasterDataKind.values) k.route: k};

  test('every master-data editor has a card on the Master data page', () {
    final missing = [
      for (final r in _masterDataEditors.keys)
        if (!cards.containsKey(r)) r,
    ];
    expect(
      missing,
      isEmpty,
      reason: 'give each a MasterDataKind in lib/app/master_data/master_data_kinds.dart',
    );
  });

  test('every card opens a master-data editor named here', () {
    final unnamed = [
      for (final r in cards.keys)
        if (!_masterDataEditors.containsKey(r)) r,
    ];
    expect(
      unnamed,
      isEmpty,
      reason: 'name the screen in _masterDataEditors with what it edits',
    );
  });

  test(
    'every editor named here is a registered route that asks a permission',
    () {
      final registered = {for (final r in routeRules) r.pattern};
      for (final r in _masterDataEditors.keys) {
        expect(
          registered,
          contains(r),
          reason: '$r is not in route_classes.dart',
        );
        expect(
          routePermissions[r],
          isNotNull,
          reason: '$r asks no permission in route_access.dart',
        );
      }
    },
  );
}
