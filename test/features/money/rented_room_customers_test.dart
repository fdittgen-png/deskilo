// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lease of a rented room says whether the business may rent it on to customers: one switch in its form, with what it
// decides under it, saved and read back. It is asked only where the business rents places out to customers; elsewhere it is
// absent and what the lease says stays.
import 'package:deskilo/core/demo/data/room_rental_repository.dart';
import 'package:deskilo/core/demo/seed/demo_room_seed.dart';
import 'package:deskilo/features/money/domain/room_rental.dart';
import 'package:deskilo/features/money/presentation/widgets/rented_rooms_sheet.dart';
import 'package:deskilo/features/money/providers/room_rental_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _en = AppLocalizationsEn();
const _rentingOut = {WorkspaceFeature.externalRooms, WorkspaceFeature.spaceRental, WorkspaceFeature.billingCustomers};

Finder _key(String k) => find.byKey(ValueKey(k));

/// Two pumps past the form's own movement; no pumpAndSettle.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Taps what [finder] finds, brought into view first.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _settle(tester);
}

/// Opens the lease of the Demo's studio in a business with [features] on, on a screen [width] wide.
Future<void> _openLease(
  WidgetTester tester,
  FakeRoomRentalRepository rooms, {
  Set<WorkspaceFeature> features = _rentingOut,
  double width = 1440,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        roomRentalRepositoryProvider.overrideWithValue(rooms),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        enabledFeatureKeysFromWorkspace,
        suppliersProvider.overrideWith(
          (ref, ws) async => const [Supplier(id: 'demo-supplier-immo', number: '1', name: 'Immobilière du Midi')],
        ),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Scaffold(body: SingleChildScrollView(child: RentedRoomsView(workspaceId: 'ws'))),
      ),
    ),
  );
  await _settle(tester);
  await _tap(tester, _key('room-edit-demo-room-studio'));
}

/// The studio's lease as it is stored.
Future<RoomRental> _lease(FakeRoomRentalRepository rooms) async =>
    (await rooms.fetchOverview('ws')).rentals.singleWhere((r) => r.officeId == 'demo-room-studio');

/// Whether the form's switch is on.
bool _isOn(WidgetTester tester) => tester
    .widget<SwitchListTile>(find.descendant(of: _key('room-rent-customers'), matching: find.byType(SwitchListTile)))
    .value;

void main() {
  for (final width in const [390.0, 768.0, 1440.0]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('at ${width.toInt()} px, text $scale: the switch says what it decides, is saved and read back', (tester) async {
        final rooms = seedDemoRooms(DateTime(2026, 10, 18));
        await _openLease(tester, rooms, width: width, textScale: scale);
        expect(_isOn(tester), isFalse, reason: 'a lease is closed to customers until the business says otherwise');
        expect(find.text(_en.roomRentFieldCustomers), findsOneWidget);
        expect(find.text(_en.roomRentFieldCustomersHelp), findsOneWidget);
        expect(
          tester.getTopLeft(_key('room-rent-customers')).dy,
          greaterThan(tester.getTopLeft(_key('room-rent-all')).dy),
          reason: 'below who may book the room',
        );
        await _tap(tester, _key('room-rent-customers'));
        await _tap(tester, _key('room-rent-save'));
        expect((await _lease(rooms)).openToCustomers, isTrue);
        expect((await _lease(rooms)).audienceAll, isTrue, reason: 'who may book the room is another question');
        expect(find.text(_en.roomRentCustomersOpen), findsOneWidget);

        await _tap(tester, _key('room-edit-demo-room-studio'));
        expect(_isOn(tester), isTrue);
        await _tap(tester, _key('room-rent-customers'));
        await _tap(tester, _key('room-rent-save'));
        expect((await _lease(rooms)).openToCustomers, isFalse);
        expect(find.text(_en.roomRentCustomersOpen), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final off in const [WorkspaceFeature.spaceRental, WorkspaceFeature.billingCustomers]) {
    testWidgets('without ${off.name} the switch is absent and the lease keeps what it says', (tester) async {
      final rooms = seedDemoRooms(DateTime(2026, 10, 18));
      await _openLease(tester, rooms);
      await _tap(tester, _key('room-rent-customers'));
      await _tap(tester, _key('room-rent-save'));
      await _openLease(tester, rooms, features: _rentingOut.difference({off}));
      expect(_key('room-rent-save'), findsOneWidget);
      expect(_key('room-rent-customers'), findsNothing);
      await _tap(tester, _key('room-rent-save'));
      expect((await _lease(rooms)).openToCustomers, isTrue);
    });
  }

  test('a server that does not know the switch answers a lease closed to customers', () {
    final answer = {
      'id': 'r-1',
      'revision': 1,
      'office_id': 'o-1',
      'supplier_id': 's-1',
      'available_from': '2027-04-10',
      'status': 'active',
      'audience': const <Object?>[],
      'fees': const <Object?>[],
    };
    expect(RoomRental.fromJson(answer).openToCustomers, isFalse);
    expect(RoomRental.fromJson({...answer, 'open_to_customers': true}).openToCustomers, isTrue);
  });
}
