// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reference business is connected to its French platform, for both ways: one invoice has already gone and its
// receipt says delivered, Chiara's submission, whose answer was lost, is the one an issuer settles
// (demo_money_seed.dart), and its suppliers' invoices arrive by themselves (demo_arrived_einvoices_seed.dart). The
// Demo's platform lives in memory: whatever address stands here, nothing is sent to it.
import 'package:deskilo/features/money/domain/einvoice_gateway.dart';
import 'package:deskilo/features/money/domain/french_platform.dart';

import '../data/demo_money.dart';
import 'demo_people_seed.dart';

/// When the platform was last asked for new invoices before [now]: the server asks at 13 minutes past each hour.
DateTime demoPlatformLastAsked(DateTime now) => now.subtract(
  Duration(
    minutes: (now.minute - 13) % 60,
    seconds: now.second,
    milliseconds: now.millisecond,
    microseconds: now.microsecond,
  ),
);

/// Connects the platform, with receiving on, and records the invoice of Ada that already went.
void seedDemoEInvoiceChannel(DemoMoney money, DateTime now) {
  money
    ..einvoiceGateway = const EInvoiceGatewayConfig(configured: true, provider: EInvoiceProvider.frPa)
    ..einvoiceConfig.addAll({
      'provider': EInvoiceProvider.frPa.wire,
      for (final MapEntry(:key, :value) in FrenchPlatform.superPdp.preset.entries) key.wire: value,
      EInvoiceField.clientId.wire: 'demo-client',
      EInvoiceField.clientSecret.wire: 'demo',
    });
  money.eInvoices
    ..testId = 'demo-einvoice-test'
    ..testVerdict = EInvoiceTestVerdict.accepted
    // a test account of the business's own: nothing leaves the Demo
    ..connection = const EInvoiceConnection(companyName: demoSpaceName, live: false, numberMatches: true)
    ..receiving = EInvoiceReceiving(receiving: true, everOn: true, lastAskedAt: demoPlatformLastAsked(now));
  final sent = money.invoices.where((i) => i.id == 'demo-invoice-ada');
  if (sent.isEmpty) return;
  final at = sent.first.issuedAt.add(const Duration(hours: 2));
  money.transmissions['demo-invoice-ada'] = InvoiceTransmission(
    id: 'demo-transmission-ada',
    invoiceId: 'demo-invoice-ada',
    status: EInvoiceSubmissionStatus.accepted,
    sentAt: at,
    format: 'ubl',
    externalId: 'platform-demo-ada',
    receipt: const {'state': 'delivered'},
    receiptAt: at.add(const Duration(hours: 1)),
  );
}
