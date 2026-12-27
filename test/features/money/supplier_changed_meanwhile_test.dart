// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two people change the same supplier, its terms or one of its contacts: whoever saves second is told what changed, keeps what
// they typed and decides, value by value. Driven through the stores of the Demo.
import 'dart:async';

import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/failure/saved_as_seen.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/supplier_commands.dart';
import 'package:deskilo/features/money/domain/supplier_contact.dart';
import 'package:deskilo/features/money/domain/supplier_saved_values.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_contact_form.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_contacts_dialog.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_dialogs.dart';
import 'package:deskilo/features/money/providers/supplier_contact_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The suppliers in memory, with a connection that can fail and a count of what was sent.
class _Suppliers extends FakeSupplierRepository {
  bool down = false;
  final sent = <SupplierDraft>[];

  @override
  Future<String> save(String workspaceId, SupplierDraft draft) async {
    sent.add(draft);
    if (down) throw TimeoutException('no answer');
    return super.save(workspaceId, draft);
  }
}

/// One supplier with a contact, and what somebody else does to them.
class _World {
  final suppliers = _Suppliers();
  final contacts = InMemorySupplierContacts();
  late Supplier supplier;

  /// The supplier as both people read it.
  Future<void> start() async {
    await suppliers.save('ws', const SupplierDraft(name: 'Papier', street: 'Old street 1', city: 'Paris', countryCode: 'FR', contact: 'Jo'));
    suppliers.sent.clear();
    supplier = suppliers.suppliers.single;
    final role = (await contacts.roles('ws')).last;
    contacts.seed('ws', SupplierContact(id: 'c1', supplierId: supplier.id, name: 'Jo', roleId: role.id, email: 'jo@x.test', phone: '1'));
  }

  /// Ada saves [change] of the supplier as it is now.
  Future<void> ada(SupplierDraft Function(SupplierDraft now) change) async {
    final before = supplierSavedValues(SupplierDraft.of(suppliers.suppliers.single));
    final after = change(SupplierDraft.of(suppliers.suppliers.single));
    await suppliers.save('ws', after);
    suppliers.sent.clear();
    final notes = suppliers.notes[supplier.id] ??= {};
    for (final column in SeenChanges.between(before, supplierSavedValues(after)).changed.keys) {
      notes[column] = (at: DateTime(2026, 12, 24), by: 'Ada');
    }
  }

  Supplier get stored => suppliers.suppliers.single;
}

/// Shows a page with a button that opens [open].
Future<void> _open(WidgetTester tester, _World world, void Function(BuildContext context) open, {Locale? locale, double scale = 1}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [supplierContactRepositoryProvider.overrideWithValue(world.contacts)],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: Builder(builder: (context) => Scaffold(body: TextButton(onPressed: () => open(context), child: const Text('open')))),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Opens the form of the supplier as it was read first; what it was closed with is added to [closed].
Future<List<SupplierDialogResult?>> _form(WidgetTester tester, _World world, {Locale? locale, double scale = 1}) async {
  final closed = <SupplierDialogResult?>[];
  await _open(tester, world, locale: locale, scale: scale, (context) async {
    closed.add(
      await showSupplierDialog(
        context,
        world.supplier,
        onSave: (draft) => SupplierCommands(world.suppliers).save('ws', draft),
        reference: ActiveTaxReference.current,
        business: (country: 'FR', lookupWorkspaceId: null, byCode: null),
      ),
    );
  });
  return closed;
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// The text in the field of [key].
String _text(WidgetTester tester, String key) =>
    tester.widget<EditableText>(find.descendant(of: _key(key), matching: find.byType(EditableText))).controller.text;

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

SupplierDraft _with(SupplierDraft d, Map<String, Object?> values) => supplierDraftWith(d, values);

void main() {
  group('the form of a supplier', () {
    testWidgets('values that do not touch each other both stand', (tester) async {
      final world = _World();
      await world.start();
      final closed = await _form(tester, world);
      await world.ada((now) => _with(now, {'city': 'Lyon'}));
      await tester.enterText(_key('supplier-street'), 'New street 2');
      await _tap(tester, 'supplier-save');
      expect(closed.single, isA<SupplierDialogSaved>());
      expect((world.stored.street, world.stored.city), ('New street 2', 'Lyon'));
      expect(supplierChanges(world.suppliers.sent.single).changed, {'street': 'New street 2'}, reason: 'only what was changed is sent');
    });

    testWidgets('nothing changed: nothing is sent and the form closes', (tester) async {
      final world = _World();
      await world.start();
      final closed = await _form(tester, world);
      await _tap(tester, 'supplier-save');
      expect(closed.single, isA<SupplierDialogSaved>());
      expect(world.suppliers.sent, isEmpty);
    });

    testWidgets('Keep mine: both values, who and when; the next press saves', (tester) async {
      final world = _World();
      await world.start();
      final closed = await _form(tester, world);
      await world.ada((now) => _with(now, {'street': 'Ada street 3'}));
      await tester.enterText(_key('supplier-street'), 'New street 2');
      await tester.enterText(_key('supplier-contact'), 'Mia');
      await _tap(tester, 'supplier-save');
      expect(closed, isEmpty);
      expect(find.textContaining('Ada street 3 now, you saw Old street 1. Changed by Ada on'), findsOneWidget);
      expect(find.descendant(of: _key('moved-street'), matching: find.byType(TextButton)), findsNWidgets(2));
      expect((_text(tester, 'supplier-street'), _text(tester, 'supplier-contact')), ('New street 2', 'Mia'));
      expect(world.stored.contact, 'Jo', reason: 'nothing of the refused save is stored');
      await _tap(tester, 'moved-keep-street');
      expect(closed, isEmpty, reason: 'the person presses Save');
      await _tap(tester, 'supplier-save');
      expect(closed, hasLength(1));
      expect((world.stored.street, world.stored.contact), ('New street 2', 'Mia'));
    });

    testWidgets('Take theirs puts the stored value in and keeps the rest', (tester) async {
      final world = _World();
      await world.start();
      final closed = await _form(tester, world);
      await world.ada((now) => _with(now, {'street': 'Ada street 3'}));
      await tester.enterText(_key('supplier-street'), 'New street 2');
      await tester.enterText(_key('supplier-contact'), 'Mia');
      await _tap(tester, 'supplier-save');
      await _tap(tester, 'moved-take-street');
      expect((_text(tester, 'supplier-street'), _text(tester, 'supplier-contact')), ('Ada street 3', 'Mia'));
      await _tap(tester, 'supplier-save');
      expect(closed, hasLength(1));
      expect((world.stored.street, world.stored.contact), ('Ada street 3', 'Mia'));
    });

    testWidgets('two moved fields are decided one by one, and a second conflict is asked again', (tester) async {
      final world = _World();
      await world.start();
      final closed = await _form(tester, world);
      await world.ada((now) => _with(now, {'street': 'Ada street 3', 'name': 'Papier Ada'}));
      await tester.enterText(_key('supplier-street'), 'New street 2');
      await tester.enterText(_key('supplier-name'), 'Papier Bob');
      await _tap(tester, 'supplier-save');
      expect((_key('moved-street').evaluate().length, _key('moved-name').evaluate().length), (1, 1));
      await _tap(tester, 'moved-take-name');
      await _tap(tester, 'moved-keep-street');
      await world.ada((now) => _with(now, {'street': 'Ada street 4'}));
      await _tap(tester, 'supplier-save');
      expect(closed, isEmpty);
      expect(find.textContaining('Ada street 4 now, you saw Ada street 3'), findsOneWidget);
      await _tap(tester, 'moved-keep-street');
      await _tap(tester, 'supplier-save');
      expect(closed, hasLength(1));
      expect((world.stored.name, world.stored.street), ('Papier Ada', 'New street 2'));
    });

    testWidgets('a tax number comes with its kind, a country with its region', (tester) async {
      final world = _World();
      await world.start();
      await _form(tester, world);
      await world.ada((now) => _with(now, {'tax_id_entered': 'FR40303265045', 'tax_id_kind': 'vat_group', 'country_code': 'DE', 'subdivision': 'BY'}));
      await tester.enterText(_key('supplier-tax-id'), 'FR83404833048');
      await tester.enterText(find.descendant(of: _key('supplier-country'), matching: find.byType(EditableText)).first, 'BE');
      await _tap(tester, 'supplier-save');
      expect(find.textContaining('FR40303265045 (VAT group) now'), findsOneWidget);
      await _tap(tester, 'moved-take-tax_id_entered');
      await _tap(tester, 'moved-take-country_code');
      await _tap(tester, 'supplier-save');
      expect((world.stored.taxIdKind, world.stored.countryCode, world.stored.subdivision), (SupplierIdKind.vatGroup, 'DE', 'BY'));
    });

    testWidgets('a failed connection keeps the text, and the next press saves', (tester) async {
      final world = _World();
      await world.start();
      final closed = await _form(tester, world);
      world.suppliers.down = true;
      await tester.enterText(_key('supplier-street'), 'New street 2');
      await _tap(tester, 'supplier-save');
      expect((closed.length, _text(tester, 'supplier-street')), (0, 'New street 2'));
      world.suppliers.down = false;
      await _tap(tester, 'supplier-save');
      expect((closed.length, world.stored.street), (1, 'New street 2'));
    });

    for (final width in [390.0, 768.0, 1440.0]) {
      testWidgets('the notes fit ${width.toInt()} px in German at twice the text size', (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final world = _World();
        await world.start();
        await _form(tester, world, locale: const Locale('de'), scale: 2);
        await world.ada((now) => _with(now, {'street': 'Eine lange Straße in Ada 3', 'city': 'Lyon'}));
        await tester.enterText(_key('supplier-street'), 'New street 2');
        await tester.enterText(_key('supplier-city'), 'Metz');
        await _tap(tester, 'supplier-save');
        expect((_key('moved-street').evaluate().length, _key('moved-city').evaluate().length), (1, 1));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the contacts and the terms', () {
    Future<void> open(WidgetTester tester, _World world) =>
        _open(tester, world, (context) => unawaited(showSupplierContactsDialog(context, 'ws', world.supplier)));

    testWidgets('a term somebody else changed is told, and decided', (tester) async {
      final world = _World();
      await world.start();
      await open(tester, world);
      world.contacts.notes[world.supplier.id] = {'payment_term_days': (at: DateTime(2026, 12, 24), by: 'Ada')};
      await world.contacts.saveTerms('ws', world.supplier.id, const SupplierTerms(paymentTermDays: 30, orderLeadDays: 4), requestId: 'r');
      await tester.enterText(_key('supplier-terms-payment-days'), '45');
      await _tap(tester, 'supplier-terms-save');
      expect(find.textContaining('is 30 now, you saw empty. Changed by Ada'), findsOneWidget);
      expect(_text(tester, 'supplier-terms-payment-days'), '45');
      expect(_text(tester, 'supplier-terms-lead-days'), '4', reason: 'a field nobody touched shows what is stored now');
      await _tap(tester, 'moved-keep-payment_term_days');
      await _tap(tester, 'supplier-terms-save');
      final terms = await world.contacts.terms('ws', world.supplier.id);
      expect((terms.paymentTermDays, terms.orderLeadDays), (45, 4));
    });

    testWidgets('a contact: what was typed stays, theirs is taken', (tester) async {
      final world = _World();
      await world.start();
      await open(tester, world);
      await _tap(tester, 'supplier-contact-c1');
      expect(find.byType(SupplierContactFields), findsOneWidget);
      final held = (await world.contacts.contacts('ws', world.supplier.id)).single;
      await world.contacts.saveContact('ws', supplierContactWith(supplierContactDraftOf(held), {'phone': '2'}), requestId: 'r');
      await tester.enterText(_key('supplier-contact-phone'), '3');
      await tester.enterText(_key('supplier-contact-note'), 'calls back');
      await _tap(tester, 'supplier-contact-save');
      expect((_text(tester, 'supplier-contact-phone'), _text(tester, 'supplier-contact-note')), ('3', 'calls back'));
      await _tap(tester, 'moved-take-phone');
      expect(_text(tester, 'supplier-contact-phone'), '2');
      await _tap(tester, 'supplier-contact-save');
      final saved = (await world.contacts.contacts('ws', world.supplier.id)).single;
      expect((saved.phone, saved.note), ('2', 'calls back'));
    });
  });
}
