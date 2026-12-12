// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4910 -- a form sheet saves through its own scope: the page under it is built
// again while it is open (the window goes to a phone's width and back, and the
// app's shell builds the page anew for each window class), and the save still
// lands, the sheet closes and nothing breaks. One sheet in each container a
// form task takes: the phone's sheet, the tablet's dialog, the desk's panel.
import 'package:deskilo/core/ui/adaptive/window_class.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/features/money/presentation/screens/expense_categories_screen.dart';
import 'package:deskilo/features/money/presentation/screens/service_categories_screen.dart';
import 'package:deskilo/features/money/presentation/screens/supplier_contact_roles_screen.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import 'package:deskilo/features/money/providers/expense_category_providers.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:deskilo/features/money/providers/supplier_contact_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Atelier',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

/// As the app's shell does: the page is built anew when the window class
/// changes, so the page that opened the sheet is gone when the window returns.
class _Shell extends StatelessWidget {
  const _Shell(this.page);

  final Widget page;

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: ValueKey(WindowClass.of(context)), child: page);
}

/// One sheet: its page, what it saves into, its keys, and the saved names.
typedef _Case = ({
  String container,
  Size size,
  Widget page,
  List<Override> overrides,
  String add,
  String field,
  String save,
  Future<Iterable<String>> Function() saved,
});

List<_Case> _cases() {
  final expenses = InMemoryExpenseCategories();
  final services = InMemoryServiceCategories();
  final contacts = InMemorySupplierContacts();
  final workspace = currentWorkspaceProvider.overrideWith((ref) async => _workspace);
  return [
    (
      container: 'task-sheet',
      size: const Size(390, 844),
      page: const ExpenseCategoriesScreen(),
      overrides: [workspace, expenseCategoryRepositoryProvider.overrideWithValue(expenses)],
      add: 'expense-category-add',
      field: 'expense-category-name',
      save: 'expense-category-save',
      saved: () async => (await expenses.categories('ws-1')).map((c) => c.label),
    ),
    (
      container: 'task-dialog',
      size: const Size(700, 900),
      page: const ServiceCategoriesScreen(),
      overrides: [workspace, serviceCategoryRepositoryProvider.overrideWithValue(services)],
      add: 'service-category-add',
      field: 'service-category-name',
      save: 'service-category-save',
      saved: () async => (await services.categories('ws-1')).map((c) => c.label),
    ),
    (
      container: 'task-side-panel',
      size: const Size(1440, 900),
      page: const SupplierContactRolesScreen(),
      overrides: [workspace, supplierContactRepositoryProvider.overrideWithValue(contacts)],
      add: 'supplier-contact-role-add',
      field: 'supplier-contact-role-name',
      save: 'supplier-contact-role-save',
      saved: () async => (await contacts.roles('ws-1')).map((r) => r.label),
    ),
  ];
}

/// The control: a sheet whose save reads through the page that opened it, as
/// every sheet did before #4910.
final _saves = Provider<List<String>>((ref) => []);

/// What the control's save ran into.
final _broken = <StateError>[];

class _PageRefSheet extends ConsumerWidget {
  const _PageRefSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: TextButton(
      key: const ValueKey('page-ref-add'),
      onPressed: () => showAppFormSheet(
        context,
        AppFormSheet(
          title: 'Add',
          submitLabel: 'Save',
          submitKey: const ValueKey('page-ref-save'),
          onSubmit: () async {
            try {
              ref.read(_saves).add('Kept');
            } on StateError catch (e) {
              _broken.add(e);
              return 'broken';
            }
            return null;
          },
          builder: (context, refresh) => const [Text('Page ref')],
        ),
      ),
      child: const Text('Add'),
    ),
  );
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  for (final c in _cases()) {
    testWidgets('#4910 the ${c.container}: the page is built again under the '
        'open sheet, and the save still lands', (tester) async {
      await pumpApp(tester, _Shell(c.page), size: c.size, overrides: c.overrides);
      await tester.pumpAndSettle();
      await _tap(tester, c.add);
      expect(find.byKey(ValueKey(c.container)), findsOneWidget);
      await tester.enterText(
        find.descendant(of: find.byKey(ValueKey(c.field)), matching: find.byType(EditableText)),
        'Kept',
      );
      await tester.pump();

      // 1440 -> 390 -> back, or 390 -> 1440 -> back: the page is built anew.
      tester.view.physicalSize = c.size.width < 600 ? const Size(1440, 900) : const Size(390, 844);
      await tester.pumpAndSettle();
      tester.view.physicalSize = c.size;
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey(c.container)), findsOneWidget);
      expect(find.text('Kept'), findsWidgets);

      await _tap(tester, c.save);
      expect(tester.takeException(), isNull);
      expect(await c.saved(), contains('Kept'));
      expect(find.byKey(ValueKey(c.container)), findsNothing);
    });
  }

  testWidgets('#4910 the control: a sheet that saves through the page that '
      'opened it breaks once that page is built again', (tester) async {
    await pumpApp(tester, const _Shell(_PageRefSheet()), size: const Size(1440, 900));
    await _tap(tester, 'page-ref-add');
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    _broken.clear();
    await _tap(tester, 'page-ref-save');
    expect(_broken, hasLength(1), reason: 'the page that opened the sheet is gone: its ref cannot read');
  });
}
