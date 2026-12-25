// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Suppliers' invoices arrive in the Demo's reference business by themselves: one waits and is in the inbox once
// somebody opened it, one is addressed to another company and stays apart until a person files it. Its French platform
// is connected and receiving is on.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_stores.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/application/einvoice_arrivals.dart';
import 'package:deskilo/features/money/domain/einvoice_gateway.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/inbound_einvoice.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_practice_owner_walk.dart';

/// The reference business.
const _home = 'ws-1';

final _words = AppLocalizationsEn();

/// Lets a page of the Demo read and draw, without waiting for its endless animations.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// How many invoices "What needs you" asks the person to match or reject.
Future<int> _asked(ProviderContainer container) async => (await container.read(attentionProvider.future))
    .singleWhere((l) => l.source == 'eInvoiceInbox')
    .count;

void main() {
  test('one waits and is filed on opening, one is another company\'s and is filed only by a person', () async {
    final inbox = buildDemoSpaceStores(DemoFixture.build(), DemoSpaceKey.home).buying.inbox;
    final arrived = await inbox.fetchDeliveries(_home);
    expect(arrived.map((d) => (d.state, d.reason)), [
      (DeliveryState.waiting, null),
      (DeliveryState.setAside, DeliveryReason.otherCompany),
    ]);
    final before = (await inbox.fetchInbox(_home)).length;

    final arrivals = EInvoiceArrivals(inbox);
    expect(await arrivals.fileWaiting(_home, goOn: () => true), isTrue);
    final filed = await inbox.fetchInbox(_home);
    expect(filed, hasLength(before + 1));
    expect((filed.first.supplierName, filed.first.grossCents), ('Énergie du Languedoc', 28800));
    expect(filed.first.status, InboxStatus.received, reason: 'nothing is decided on arrival');
    expect(await inbox.arrivedByPlatform(_home, filed.first.id), isTrue);

    // a second opening files nothing twice
    expect(await arrivals.fileWaiting(_home, goOn: () => true), isFalse);
    expect(await inbox.fetchInbox(_home), hasLength(before + 1));

    // the other one is addressed to a company with another number, and a person may still want it
    final apart = (await inbox.fetchDeliveries(_home)).single;
    expect(await arrivals.fileAllTheSame(apart.id), (state: DeliveryState.filed, reason: null));
    expect(await inbox.fetchDeliveries(_home), isEmpty);
  });

  test('the number the business holds today decides whose an invoice is', () async {
    final fixture = DemoFixture.build();
    final inbox = buildDemoSpaceStores(fixture, DemoSpaceKey.home).buying.inbox;
    final waits = (await inbox.fetchDeliveries(_home)).first;
    final rows = fixture.workspaces.workspaces;
    final at = rows.indexWhere((w) => w.id == _home);
    rows[at] = rows[at].copyWith(legalId: '99988877700011');
    final file = await inbox.fetchDeliveryFile(waits.id);
    final parsed = parseInboundEInvoice(String.fromCharCodes(file.bytes!));
    expect(await inbox.fileDelivery(waits.id, parsed), (state: DeliveryState.setAside, reason: DeliveryReason.otherCompany));
  });

  test('the platform is connected, receiving is on, and it was asked at its last round of the Demo\'s day', () async {
    final fixture = DemoFixture.build();
    final platform = fixture.money.eInvoices;
    final status = await platform.fetchEInvoiceStatus(_home);
    expect((status.configured, status.provider), (true, EInvoiceProvider.frPa));
    expect(status.fields.keys, isNot(contains('client_secret')), reason: 'a secret is never shown again');
    final found = await platform.checkEInvoiceConnection(_home);
    expect((found.failure, found.live, found.numberMatches), (null, false, true));

    final receiving = await platform.fetchEInvoiceReceiving(_home);
    expect((receiving.receiving, receiving.everOn, receiving.problem), (true, true, null));
    final asked = receiving.lastAskedAt!;
    expect(asked.minute, 13, reason: 'the platform is asked at 13 minutes past each hour');
    final ago = fixture.seededAt.difference(asked);
    expect(ago.isNegative, isFalse);
    expect(ago, lessThan(const Duration(hours: 1)));
    final arrived = await buildDemoSpaceStores(fixture, DemoSpaceKey.home).buying.inbox.fetchDeliveries(_home);
    expect(arrived.where((d) => d.arrivedAt!.isAfter(asked)), isEmpty, reason: 'nothing arrives before it is asked for');
  });

  test('without the access nothing is received, and a new access does not turn it on again', () async {
    final platform = DemoFixture.build().money.eInvoices;
    await platform.clearEInvoiceCredentials(_home);
    expect((await platform.fetchEInvoiceReceiving(_home)).receiving, isFalse);
    await platform.setEInvoiceCredentials(_home, const {'provider': 'fr_pa', 'client_id': 'other'});
    final again = await platform.fetchEInvoiceReceiving(_home);
    expect((again.receiving, again.everOn), (false, true));
  });

  for (final width in const [390.0, 1440.0]) {
    testWidgets('at ${width.toInt()} px the owner finds it filed, the other apart, and three still to decide', (tester) async {
      final (_, container, router) = await openDemoSpaceAsOwner(tester, space: 'pezenas', size: Size(width, 6000));
      final keep = container.listen(attentionProvider, (_, _) {});
      addTearDown(keep.close);
      // by hand: the telecom invoice received earlier, the one that waits and the one set aside
      expect(await _asked(container), 3);

      router.go('/einvoice-config');
      await _settle(tester);
      expect(find.textContaining('Énergie du Languedoc · EL-55871'), findsOneWidget);
      expect(find.textContaining(_words.eInvoiceArrivedOtherCompany), findsOneWidget);
      final toggle = find.descendant(
        of: find.byKey(const ValueKey('einvoice-receiving-switch')),
        matching: find.byType(Switch),
      );
      expect(tester.widget<Switch>(toggle).value, isTrue);
      expect(tester.takeException(), isNull);

      // by hand: the telecom invoice, the one filed on opening and the one still set aside
      expect(await _asked(container), 3);
      final id = container.read(currentWorkspaceProvider).value!.id;
      expect(id, _home);
    });
  }
}
