// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The billing customers page by the room it has. Invariant: at the desk the
// customers are a table over the window -- name, city, country, VAT number,
// invoice e-mail, billed as, business link -- filtered by typing; on a phone
// they are two-line cards with a chevron. A customer opens as a record that
// everyone the page admits reads: beside the table on a large window, as the
// page below it, and a window dragged narrow and wide again keeps it open
// with what was typed in its editor. "Add a customer" is the one filled
// action of the page (in the bar, under the thumb on a phone). The editor
// is one column on a phone and holds its short fields in pairs at the desk;
// the business link and the account access open as tasks. At every width, in the five languages and at 1.3 text,
// nothing overflows, no title is cut and every control is a named target of
// 48 dp.
import 'dart:async';

import 'package:deskilo/core/demo/data/fake_billing_access.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/core/ui/adaptive/task_choice.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/core/ui/kit/bottom_action_bar.dart';
import 'package:deskilo/core/ui/kit/records_table_footer.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/core/ui/loading_view.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_customer_record.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart';

final _en = AppLocalizationsEn();
final _now = DateTime.utc(2026, 11, 24, 9);

const _customers = [
  BillingParty(
    subjectId: 'c-1',
    revision: 2,
    capacity: 'business',
    draft: BillingPartyDraft(
      company: 'Atelier Lumi',
      street: '1 rue du Port',
      postalCode: '34120',
      city: 'Pezenas',
      countryCode: 'FR',
      vatId: 'FR40303265045',
      phone: '+33 4 67 00 00 00',
    ),
  ),
  BillingParty(
    subjectId: 'c-2',
    revision: 1,
    capacity: 'consumer',
    draft: BillingPartyDraft(
      courtesy: 'Dr.',
      firstName: 'Mara',
      lastName: 'Weiss',
      city: 'Leipzig',
      countryCode: 'DE',
    ),
  ),
  BillingParty(
    subjectId: 'c-3',
    revision: 1,
    capacity: 'business',
    draft: BillingPartyDraft(
      company: 'Nordlicht GmbH',
      city: 'Hamburg',
      countryCode: 'DE',
      vatId: 'DE123456789',
    ),
  ),
];

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

Rect _rect(WidgetTester tester, String key) => tester.getRect(_key(key));

/// The page with three customers, the first a verified business; [record]
/// opens that customer's record.
Future<void> _open(
  WidgetTester tester,
  Size size, {
  Locale? locale,
  double? textScale,
  bool seeded = true,
  String? record,
  Set<WorkspacePermission>? permissions,
  List<Override> more = const [],
}) async {
  final customers = FakeBillingCustomerRepository();
  if (seeded) {
    for (final customer in _customers) {
      customers.seed('ws-1', customer);
    }
  }
  final links =
      FakeBillingPartyLinkRepository(
        businesses: const {'ws-1': 'Here', 'ws-lumi': 'Atelier Lumi SARL'},
      )..seed(
        'ws-1',
        'Atelier Lumi',
        BillingPartyLink(
          id: 'link-1',
          subjectId: 'c-1',
          targetWorkspaceId: 'ws-lumi',
          state: BillingPartyLinkState.confirmed,
          requestedAt: DateTime.utc(2026, 11, 20),
        ),
      );
  await pumpApp(
    tester,
    const BillingCustomersScreen(),
    size: size,
    locale: locale,
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingPartyLinkRepositoryProvider.overrideWithValue(links),
      billingAccessRepositoryProvider.overrideWithValue(
        FakeBillingAccessRepository(
          clock: () => _now,
          customerOf: (w, id) =>
              _customers.where((c) => c.subjectId == id).firstOrNull,
          workspaceNameOf: (_) => 'Here',
        ),
      ),
      if (permissions != null)
        myPermissionsProvider.overrideWithValue(permissions),
      ...more,
    ],
  );
  await _settle(tester);
  if (record != null) {
    await tester.tap(_key('billing-customer-row-$record'));
    await _settle(tester);
  }
}

/// The list of the open record, which builds only what is near the visible part.
Finder get _record => find
    .descendant(
      of: find.byType(BillingCustomerRecord),
      matching: find.byType(Scrollable),
    )
    .first;

/// Goes through the open record from its top to its end and calls [look] at
/// every stop, so that what is further down is seen too.
Future<void> _walkRecord(WidgetTester tester, void Function() look) async {
  final position = tester.state<ScrollableState>(_record).position;
  look();
  while (position.pixels < position.maxScrollExtent) {
    position.jumpTo(
      (position.pixels + 300).clamp(0, position.maxScrollExtent).toDouble(),
    );
    await _settle(tester);
    look();
  }
}

Set<String> _problems(
  WidgetTester tester,
  double width,
  List<String> details,
) => {
  ...guardProblems(tester, width: width),
  ...cutInformationProblems(details: details),
};

/// The editor's field labelled [label].
Rect _field(WidgetTester tester, String label) =>
    tester.getRect(find.widgetWithText(AppTextField, label).first);

void main() {
  // the guards measure labels and titles: in the app's font, not the test's squares
  setUpAll(loadRealFonts);

  testWidgets('at the desk the customers are a table over the window, a '
      'column for each thing a person scans for', (tester) async {
    await _open(tester, const Size(1440, 900));
    final header = find.byType(RecordsHeader<BillingParty>);
    expect(header, findsOneWidget);
    for (final title in [
      _en.suppliersFieldName,
      _en.billingCustomerCity,
      _en.workspaceCountryLabel,
      _en.billingCustomerVatId,
      _en.billingCustomerEmail,
      _en.billingCustomerCapacity,
      _en.linkedBusinessTitle,
    ]) {
      expect(
        find.descendant(of: header, matching: find.text(title.toUpperCase())),
        findsOneWidget,
        reason: title,
      );
    }
    // the page uses the window, not a column in its middle
    expect(tester.getSize(header).width, greaterThan(1400));
    expect(find.text('Atelier Lumi'), findsOneWidget);
    expect(find.text('France'), findsOneWidget);
    expect(find.text('DE123456789'), findsOneWidget);
    expect(find.text(_en.billingCustomerConsumer), findsOneWidget);
    expect(
      tester.widget(_key('billing-customer-verified-c-1')),
      isA<StatusChip>().having((c) => c.tone, 'tone', StatusTone.ok),
    );
    expect(find.text(_en.businessLinkStateConfirmed), findsOneWidget);
    // the one filled action of the page is in its bar
    expect(tester.widget(_key('billing-customer-add')), isA<FilledButton>());
    expect(
      _rect(tester, 'billing-customer-add').bottom,
      lessThan(tester.getRect(header).top),
    );
    // what the page is for is said where there is nothing yet
    expect(find.text(_en.billingCustomersNoAccount), findsNothing);
  });

  testWidgets('typing reads the name, the city, the VAT number and the '
      'country; a search without a match keeps the table', (tester) async {
    await _open(tester, const Size(1440, 900));
    final search = _key('billing-customers-search');
    expect(find.text(_en.billingCustomersSearch), findsOneWidget);
    for (final (typed, found) in const [
      ('hamburg', 'c-3'),
      ('weiss', 'c-2'),
      ('fr4030', 'c-1'),
    ]) {
      await tester.enterText(search, typed);
      await _settle(tester);
      for (final c in _customers) {
        expect(
          _key('billing-customer-row-${c.subjectId}'),
          c.subjectId == found ? findsOneWidget : findsNothing,
          reason: typed,
        );
      }
    }
    await tester.enterText(search, 'nothing like it');
    await _settle(tester);
    expect(_key('billing-customer-row-c-1'), findsNothing);
    expect(search, findsOneWidget);
    expect(find.byType(RecordsFooter), findsOneWidget);
    expect(_key('billing-customers-empty'), findsNothing);
  });

  testWidgets('on a phone a customer is a two-line card with a chevron, and '
      'Add a customer is the bar under the thumb', (tester) async {
    await _open(tester, const Size(390, 844));
    expect(find.byType(RecordsHeader<BillingParty>), findsNothing);
    final card = _key('billing-customer-row-c-1');
    expect(tester.widget(card), isA<ListTile>());
    expect(
      find.descendant(of: card, matching: find.byIcon(Icons.chevron_right)),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(_key('billing-customer-verified-c-1')).data,
      '34120 Pezenas · FR · ${_en.billingCustomerBusiness} · '
      '${_en.linkedBusinessTitle}',
    );
    expect(
      find.ancestor(
        of: _key('billing-customer-add'),
        matching: find.byType(BottomActionBar),
      ),
      findsOneWidget,
    );
    expect(visibleFilledButtons(), 1);
  });

  testWidgets('with no customer the empty state says what the page is for', (
    tester,
  ) async {
    await _open(tester, const Size(1440, 900), seeded: false);
    expect(_key('billing-customers-empty'), findsOneWidget);
    expect(find.text(_en.billingCustomersEmpty), findsOneWidget);
    expect(find.text(_en.billingCustomersNoAccount), findsOneWidget);
  });

  testWidgets('while the business is read the page waits, it is not blank', (
    tester,
  ) async {
    final never = Completer<Workspace?>();
    await _open(
      tester,
      const Size(1440, 900),
      more: [currentWorkspaceProvider.overrideWith((ref) => never.future)],
    );
    expect(find.byType(LoadingView), findsOneWidget);
    expect(_key('billing-customer-add'), findsNothing);
  });

  testWidgets('on a large window a row opens the record beside the table, '
      'with its groups and its doors, and the cross closes it', (tester) async {
    // high enough that the whole record is built: its list builds only what is near the window
    await _open(tester, const Size(1440, 1800), record: 'c-1');
    final header = find.byType(RecordsHeader<BillingParty>);
    expect(header, findsOneWidget);
    expect(
      _rect(tester, 'billing-customer-title').left,
      greaterThan(tester.getRect(header).right - 1),
    );
    for (final group in [
      _en.billingCustomerIdentity,
      _en.addressTitle,
      _en.suppliersSectionTax,
      _en.suppliersFieldContact,
      _en.linkedBusinessTitle,
      _en.billingAccessAction,
    ]) {
      expect(find.text(group), findsOneWidget, reason: group);
    }
    for (final value in ['1 rue du Port', '34120', 'France', 'FR40303265045']) {
      expect(find.text(value), findsOneWidget, reason: value);
    }
    for (final door in ['edit', 'link-c-1', 'access-c-1']) {
      expect(_key('billing-customer-$door'), findsOneWidget, reason: door);
    }
    // beside the record the table keeps what names a row and how it is billed
    expect(
      find.descendant(
        of: header,
        matching: find.text(_en.billingCustomerCapacity.toUpperCase()),
      ),
      findsOneWidget,
    );
    await tester.tap(_key('billing-customer-close'));
    await _settle(tester);
    expect(_key('billing-customer-title'), findsNothing);
    expect(tester.getSize(header).width, greaterThan(1400));
  });

  testWidgets('someone who may only read opens the record and reads every '
      'field, with no door to change it', (tester) async {
    await _open(
      tester,
      const Size(1440, 900),
      record: 'c-1',
      permissions: const {WorkspacePermission.viewFinances},
    );
    final fields = {
      '1 rue du Port',
      'FR40303265045',
      '+33 4 67 00 00 00',
      _en.linkedBusinessTitle,
    };
    final read = <String>{};
    await _walkRecord(tester, () {
      read.addAll(fields.where((f) => find.text(f).evaluate().isNotEmpty));
      for (final door in ['edit', 'link-c-1', 'access-c-1', 'add']) {
        expect(_key('billing-customer-$door'), findsNothing, reason: door);
      }
      // the accesses are read by who manages the customers only
      expect(find.text(_en.billingAccessAction), findsNothing);
    });
    expect(read, fields);
  });

  testWidgets('on a phone a card opens the record as the page, and Back '
      'returns to the list', (tester) async {
    await _open(tester, const Size(390, 844), record: 'c-2');
    expect(
      tester.widget<Text>(_key('billing-customer-title')).data,
      'Mara Weiss',
    );
    expect(_key('billing-customer-close'), findsNothing);
    expect(_key('billing-customer-row-c-2'), findsNothing);
    // the record's doors are not beside a second main action
    expect(_key('billing-customer-add'), findsNothing);
    await tester.tap(_key('billing-customer-back'));
    await _settle(tester);
    expect(_key('billing-customer-title'), findsNothing);
    expect(_key('billing-customer-row-c-2'), findsOneWidget);

    // the platform's Back closes the record before it leaves the page
    await tester.tap(_key('billing-customer-row-c-2'));
    await _settle(tester);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(_key('billing-customer-title'), findsNothing);
    expect(find.byType(BillingCustomersScreen), findsOneWidget);
  });

  testWidgets('a window dragged narrow and wide again keeps the open record '
      'and what was typed in its editor', (tester) async {
    await _open(tester, const Size(1440, 900), record: 'c-3');
    await tester.tap(_key('billing-customer-edit'));
    await _settle(tester);
    final company = find.descendant(
      of: _key('billing-customer-company'),
      matching: find.byType(EditableText),
    );
    await tester.enterText(company, 'Nordlicht Studio GmbH');

    tester.view.physicalSize = const Size(390, 844);
    await _settle(tester);
    expect(find.text('Nordlicht Studio GmbH'), findsOneWidget);
    expect(_key('billing-customer-save'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1440, 900);
    await _settle(tester);
    expect(find.text('Nordlicht Studio GmbH'), findsOneWidget);
    expect(_key('billing-customer-save'), findsOneWidget);
    // the record is still the one open under its editor
    expect(
      tester.widget<Text>(_key('billing-customer-title')).data,
      'Nordlicht GmbH',
    );
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    final phone = size.width < 600;
    testWidgets('at ${size.width.toInt()} the editor holds its short fields '
        '${phone ? 'one under the other' : 'in pairs'}', (tester) async {
      await _open(tester, size, record: 'c-2');
      await tester.tap(_key('billing-customer-edit'));
      await _settle(tester);
      for (final (first, second) in [
        (_en.billingCustomerCourtesy, _en.personalInfoFirstName),
        (_en.personalInfoPostalCode, _en.billingCustomerCity),
        (_en.billingCustomerEmail, _en.billingCustomerPhone),
      ]) {
        final a = _field(tester, first);
        final b = _field(tester, second);
        if (phone) {
          expect(b.top, greaterThanOrEqualTo(a.bottom), reason: '$second under $first');
          expect(a.left, b.left, reason: '$first and $second in one column');
        } else {
          expect(a.top, b.top, reason: '$first beside $second');
          expect(a.right, lessThan(b.left), reason: '$first before $second');
        }
      }
      // a pair whose label would be cut side by side stands one under the
      // other: the registration number's label is whole
      final vat = _field(tester, _en.billingCustomerVatId);
      final legal = _field(tester, _en.billingCustomerLegalId);
      expect(
        legal.top >= vat.bottom || legal.left > vat.right,
        isTrue,
        reason: 'the two tax numbers never overlap',
      );
      await writeSheet(
        tester,
        sheet: 'money',
        name: 'customer-editor--${size.width.toInt()}',
        whole: true,
      );
      final semantics = tester.ensureSemantics();
      final details = <String>[];
      expect(
        _problems(tester, size.width, details),
        isEmpty,
        reason: details.join('\n'),
      );
      semantics.dispose();
    });

    testWidgets('at ${size.width.toInt()} the link and the access open as '
        'tasks, never as dialogs of their own', (tester) async {
      // high enough that the whole record is built: its list builds only what is near the window
      await _open(tester, Size(size.width, size.height + 400), record: 'c-3');
      for (final (door, task, close) in const [
        ('link-c-3', 'billing-link-dialog', 'billing-link-close'),
        ('access-c-3', 'billing-access-dialog', 'billing-access-close'),
      ]) {
        await tester.ensureVisible(_key('billing-customer-$door'));
        await _settle(tester);
        await tester.tap(_key('billing-customer-$door'));
        await _settle(tester);
        expect(tester.widget(_key(task)), isA<TaskChoice>());
        expect(find.byType(AlertDialog), findsNothing);
        await writeSheet(
          tester,
          sheet: 'money',
          name: '$task--${size.width.toInt()}',
          whole: true,
        );
        final semantics = tester.ensureSemantics();
        final details = <String>[];
        expect(
          _problems(tester, size.width, details),
          isEmpty,
          reason: '$task\n${details.join('\n')}',
        );
        semantics.dispose();
        await tester.tap(_key(close));
        await _settle(tester);
        expect(_key(task), findsNothing);
      }
    });
  }

  testWidgets('a code typed for the link is not dropped by a click beside '
      'the task', (tester) async {
    await _open(tester, const Size(1440, 900), record: 'c-3');
    await tester.scrollUntilVisible(
      _key('billing-customer-link-c-3'),
      200,
      scrollable: _record,
    );
    await _settle(tester);
    await tester.tap(_key('billing-customer-link-c-3'));
    await _settle(tester);
    await tester.tap(_key('billing-link-code'));
    await tester.pump();
    await tester.enterText(_key('billing-link-code'), 'ABCD-1234');
    await tester.pump();
    await tester.tapAt(const Offset(4, 450));
    await _settle(tester);
    expect(_key('unsaved-changes-dialog'), findsOneWidget);
    await tester.tap(_key('unsaved-changes-keep'));
    await _settle(tester);
    expect(find.text('ABCD-1234'), findsOneWidget);
  });

  testWidgets('Tab walks the bar, then the search, then the table from its '
      'headings', (tester) async {
    await _open(tester, const Size(1440, 900));
    final order = <String>[];
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null) continue;
      focused.visitAncestorElements((e) {
        final key = e.widget.key;
        if (key is ValueKey<String> &&
            (key.value.startsWith('billing-') ||
                key.value.startsWith('records-'))) {
          if (!order.contains(key.value)) order.add(key.value);
          return false;
        }
        return true;
      });
    }
    int at(String key) => order.indexOf(key);
    expect(at('billing-customer-add'), 0, reason: '$order');
    expect(
      at('billing-customers-search'),
      greaterThan(at('billing-customer-add')),
      reason: '$order',
    );
    expect(
      at('records-sort-name'),
      greaterThan(at('billing-customers-search')),
      reason: '$order',
    );
  });

  for (final width in const [390.0, 768.0, 1024.0, 1440.0, 1920.0]) {
    for (final record in const [null, 'c-1']) {
      final name = record == null ? 'list' : 'open record';
      testWidgets('at ${width.toInt()} the $name breaks no rule', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await _open(tester, Size(width, 900), record: record);
        expect(
          _key('billing-customer-title'),
          record == null ? findsNothing : findsOneWidget,
        );
        if (record != null) {
          await writeSheet(
            tester,
            sheet: 'money',
            name: 'customer-record--${width.toInt()}',
            whole: true,
          );
        }
        final details = <String>[];
        expect(
          _problems(tester, width, details),
          isEmpty,
          reason: details.join('\n'),
        );
        semantics.dispose();
      });
    }
  }

  for (final locale in AppLocalizations.supportedLocales) {
    for (final width in const [390.0, 1440.0]) {
      for (final record in const [null, 'c-1']) {
        final name = record == null ? 'list' : 'open record';
        testWidgets('in ${locale.languageCode} at ${width.toInt()} and 1.3 '
            'text the $name breaks no rule', (tester) async {
          final semantics = tester.ensureSemantics();
          await _open(
            tester,
            Size(width, 900),
            record: record,
            locale: locale,
            textScale: 1.3,
          );
          final details = <String>[];
          expect(
            _problems(tester, width, details),
            isEmpty,
            reason: details.join('\n'),
          );
          semantics.dispose();
        });
      }
    }
  }
}
