// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 3 -- the master-data lists of money as one recipe (MasterListPage), measured at 390 and 1440: each a
// Records page with its rows on it (the business's own fakes, seeded), the worded "New" in the page's bar, no floating
// button, the title never repeated inside the page, and the table taking the work area at the desk (its share of a
// 1440 window) while a phone shows cards. A row's edit task opens as the side panel at the desk and as a sheet on a
// phone. With SHEET=1 each case writes its sheet to build/sheets/money/.
import 'package:deskilo/core/ui/kit/master_list_page.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:deskilo/features/money/data/in_memory_accounting_export_profile_repository.dart';
import 'package:deskilo/features/money/data/in_memory_payment_term_profile_repository.dart';
import 'package:deskilo/features/money/data/in_memory_service_category_repository.dart';
import 'package:deskilo/features/money/data/in_memory_vat_filing_profile_repository.dart';
import 'package:deskilo/features/money/domain/accounting_export_profile.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';
import 'package:deskilo/features/money/domain/payment_term_profile.dart';
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:deskilo/features/money/domain/supplier_contact.dart';
import 'package:deskilo/features/money/domain/vat_filing_profile.dart';
import 'package:deskilo/features/money/presentation/screens/accounting_export_profiles_screen.dart';
import 'package:deskilo/features/money/presentation/screens/bank_accounts_screen.dart';
import 'package:deskilo/features/money/presentation/screens/expense_categories_screen.dart';
import 'package:deskilo/features/money/presentation/screens/payment_term_profiles_screen.dart';
import 'package:deskilo/features/money/presentation/screens/service_categories_screen.dart';
import 'package:deskilo/features/money/presentation/screens/supplier_contact_roles_screen.dart';
import 'package:deskilo/features/money/presentation/screens/vat_filing_profiles_screen.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_providers.dart';
import '../helpers/pump_app.dart';
import 'desk_walk_kit.dart';
import 'experience_guards.dart';

const _desk = Size(1440, 900);
const _phone = Size(390, 844);

/// One list of the slice: its address, its page, the key of its "New", and the sheet's name.
typedef _List = ({String path, Widget page, String create, String sheet});

final List<_List> _lists = [
  (path: '/money/bank-accounts', page: const BankAccountsScreen(), create: 'bank-account-add', sheet: 'bank-accounts'),
  (
    path: '/money/expense-categories',
    page: const ExpenseCategoriesScreen(),
    create: 'expense-category-add',
    sheet: 'expense-categories',
  ),
  (
    path: '/money/service-categories',
    page: const ServiceCategoriesScreen(),
    create: 'service-category-add',
    sheet: 'service-categories',
  ),
  (
    path: '/money/supplier-contact-roles',
    page: const SupplierContactRolesScreen(),
    create: 'supplier-contact-role-add',
    sheet: 'supplier-contact-roles',
  ),
  (
    path: '/money/payment-term-profiles',
    page: const PaymentTermProfilesScreen(),
    create: 'payment-term-profile-add',
    sheet: 'payment-term-profiles',
  ),
  (
    path: '/money/vat-filing-profiles',
    page: const VatFilingProfilesScreen(),
    create: 'vat-filer-add',
    sheet: 'vat-filing-profiles',
  ),
  (
    path: '/money/accounting-export-profiles',
    page: const AccountingExportProfilesScreen(),
    create: 'export-profile-add',
    sheet: 'accounting-export-profiles',
  ),
];

/// The tables of the slice: their rows and headers, for the guards' row heights and table share.
const List<Type> _rowTypes = [
  RecordRow<BankAccount>,
  RecordsHeader<BankAccount>,
  RecordRow<ExpenseCategory>,
  RecordsHeader<ExpenseCategory>,
  RecordRow<ServiceCategory>,
  RecordsHeader<ServiceCategory>,
  RecordRow<SupplierContactRole>,
  RecordsHeader<SupplierContactRole>,
  RecordRow<PaymentTermProfile>,
  RecordsHeader<PaymentTermProfile>,
  RecordRow<VatFilingProfile>,
  RecordsHeader<VatFilingProfile>,
  RecordRow<AccountingExportProfile>,
  RecordsHeader<AccountingExportProfile>,
];

const List<Type> _tableTypes = [
  RecordsHeader<BankAccount>,
  RecordsHeader<ExpenseCategory>,
  RecordsHeader<ServiceCategory>,
  RecordsHeader<SupplierContactRole>,
  RecordsHeader<PaymentTermProfile>,
  RecordsHeader<VatFilingProfile>,
  RecordsHeader<AccountingExportProfile>,
];

/// Two accounts, one archived, and a name no account carries.
class _Accounts implements BankAccountRepository {
  @override
  Future<List<BankAccount>> accounts(String workspaceId) async => const [
    BankAccount(id: 'a1', name: 'Operating', iban: 'FR7630006000011234567890189', currency: 'EUR'),
    BankAccount(id: 'a2', name: 'Old savings', currency: 'USD', archived: true),
  ];

  @override
  Future<({String id, int attached})> save(String workspaceId, BankAccount account) async => (id: account.id, attached: 0);

  @override
  Future<bool> archive(String workspaceId, String accountId) async => true;

  @override
  Future<List<UnattachedBankName>> unattached(String workspaceId) async =>
      const [UnattachedBankName(name: 'OLD BANK', currency: 'EUR', statements: 2)];
}

/// The lists' pages at their addresses, over fakes each holding rows, then [path] at [size].
Future<void> _open(WidgetTester tester, String path, Size size) async {
  final services = InMemoryServiceCategories();
  await services.save('ws-1', label: 'Rooms', requestId: 'r-1');
  await services.save('ws-1', label: 'Massages', requestId: 'r-2');
  final exports = InMemoryAccountingExportProfiles();
  await exports.save(
    'ws-1',
    settings: const DatevProfileSettings(consultantNumber: '1234567', clientNumber: '12345'),
    requestId: 'r-3',
  );
  final filers = InMemoryVatFilingProfiles();
  await filers.save(
    'ws-1',
    countryCode: 'IT',
    facts: VatFilerProfile(validFrom: DateTime(2026, 1, 15), taxOffice: 'Milano 1'),
    requestId: 'r-4',
  );
  final router = GoRouter(
    initialLocation: path,
    routes: [for (final l in _lists) GoRoute(path: l.path, builder: (_, _) => l.page)],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    overrides: [
      ...standardTestOverrides(
        serviceCategories: services,
        accountingExportProfiles: exports,
        vatFilingProfiles: filers,
        paymentTermProfiles: InMemoryPaymentTermProfiles.starter('ws-1'),
      ),
      bankAccountRepositoryProvider.overrideWithValue(_Accounts()),
      bookChartProvider.overrideWith((ref) async => (accounts: const <BookAccount>[], mappings: const <BookMapping>[])),
    ],
  );
  await tester.pumpAndSettle();
}

Finder _inAppBar(Finder f) => find.descendant(of: find.byType(AppBar), matching: f);

void main() {
  setUpAll(() => loadSheetFonts(always: true));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final l in _lists) {
    testWidgets('${l.path} at 1440: a records table across the work area, "New" worded in the bar', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, l.path, _desk);
      final details = <String>[];
      expect(
        deskGuardProblems(
          tester,
          kind: PageKind.records,
          size: _desk,
          rowTypes: _rowTypes,
          tableTypes: _tableTypes,
          details: details,
        ),
        isEmpty,
        reason: details.join('\n'),
      );
      expect(find.byType(MasterListPage), findsOneWidget);
      expect(_tableTypes.any((t) => find.byType(t).evaluate().isNotEmpty), isTrue, reason: 'a table, not cards');
      expect(_inAppBar(find.byKey(ValueKey(l.create))), findsOneWidget, reason: 'the main action is worded in the bar');
      expect(find.byType(FloatingActionButton), findsNothing);
      await writeSheet(tester, sheet: 'money', name: '${l.sheet}-1440');
      semantics.dispose();
    });

    testWidgets('${l.path} at 390: cards, the same "New" in the bar', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, l.path, _phone);
      final details = <String>[];
      expect(phoneProblems(tester, details), isEmpty, reason: details.join('\n'));
      expect(find.byKey(const ValueKey('records-rows')), findsNothing, reason: 'cards on a phone');
      expect(_inAppBar(find.byKey(ValueKey(l.create))), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      await writeSheet(tester, sheet: 'money', name: '${l.sheet}-390');
      semantics.dispose();
    });
  }

  testWidgets('/money/bank-accounts: an account opens as the side panel at the desk, a sheet on a phone, and what '
      'was typed survives the resize', (tester) async {
    await _open(tester, '/money/bank-accounts', _desk);
    await tester.tap(find.byKey(const ValueKey('bank-account-open-a1')));
    await tester.pumpAndSettle();
    final name = find.descendant(of: find.byKey(const ValueKey('bank-account-name')), matching: find.byType(EditableText));
    expect(name, findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing, reason: 'the side panel at the desk');
    await writeSheet(tester, sheet: 'money', name: 'bank-account-task-1440', whole: true);
    await tester.enterText(name, 'Operating EUR');
    await tester.pumpAndSettle();
    tester.view.physicalSize = _phone;
    await tester.pumpAndSettle();
    expect(find.text('Operating EUR', skipOffstage: false), findsOneWidget, reason: 'kept across the resize');
    await writeSheet(tester, sheet: 'money', name: 'bank-account-task-390', whole: true);
  });
}
