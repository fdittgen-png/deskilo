// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2365 — the demo space's books: last year closed by its owner and exported
// once to the accountant; #2370 the studio connected to Pennylane.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../../../features/money/domain/accounting_connection.dart';
import '../../../features/money/domain/accounting_target.dart';
import '../data/accounting_connection_repository.dart';
import '../data/book_period_repository.dart';

/// Last year closed by its owner and exported once; the studio's own periods start from it.
@visibleForTesting
FakeBookPeriodRepository seedDemoBookPeriods(DateTime now, {String? actor}) =>
    FakeBookPeriodRepository(
      today: now,
      // #2377 — the demo's exports name the person who made them, as the
      // server's log does.
      actorMemberId: actor,
      actorName: 'Ada Lindqvist',
      periods: [
        BookPeriod(
          id: 'demo-period-last-year',
          from: DateTime(now.year - 1),
          to: DateTime(now.year - 1, 12, 31),
          reason: BookPeriodReason.owner,
          closedAt: DateTime(now.year, 1, 2),
          closedBy: 'Ada Lindqvist',
        ),
      ],
      exports: [
        BookExport(
          id: 'demo-export-last-year',
          formatId: 'fec',
          from: DateTime(now.year - 1),
          to: DateTime(now.year - 1, 12, 31),
          sha256: 'a' * 64,
          byteCount: 18234,
          rowCount: 212,
          documentCount: 41,
          closedPeriod: true,
          exportedAt: DateTime(now.year, 1, 15),
          exportedByMemberId: actor,
        ),
      ],
    );

/// The studio's periods: last year as above, and the month before last handed
/// to the accountant on the first morning after it. That month then adds up.
/// The credit note issued for it a few days later belongs to the month after,
/// which nobody has sent yet (in January the file of last year holds it).
FakeBookPeriodRepository seedDemoStudioPeriods(DateTime now, {String? actor}) =>
    seedDemoBookPeriods(now, actor: actor)..exports.insert(
      0,
      BookExport(
        id: 'demo-export-month',
        formatId: 'accountant_csv',
        from: DateTime(now.year, now.month - 2),
        to: DateTime(now.year, now.month - 1, 0),
        sha256: 'd' * 64,
        byteCount: 2417,
        rowCount: 9,
        documentCount: 9,
        closedPeriod: false,
        exportedAt: DateTime(now.year, now.month - 1, 1, 8),
        exportedByMemberId: actor,
      ),
    );

/// The studio's books handed to Pennylane through a token connection: the
/// French rate and the revenue mapped, January's first invoice delivered and
/// acknowledged, a credit note whose answer never came back, waiting for its
/// readback.
FakeAccountingConnectionRepository seedDemoAccountingConnections(
  FakeBookPeriodRepository books,
  DateTime now,
) => FakeAccountingConnectionRepository(
  books: books,
  today: now,
  connections: [
    AccountingConnection(
      id: 'demo-connection-pennylane',
      issuerSiteId: 'demo-site-studio',
      targetId: 'pennylane_api',
      authKind: AccountingAuthKind.token,
      status: ConnectionStatus.connected,
      displayName: 'Pennylane — Atelier du Marché',
      remoteTenantId: '812345678',
      connectedAt: DateTime(now.year, 1, 5),
      secretsSet: const ['access_token'],
      maps: const [
        AccountingMap(
          id: 'demo-map-revenue',
          kind: AccountingMapKind.account,
          key: 'revenue',
          localId: 'ws-1-mapping-revenue',
          remoteCode: '706000',
          remoteName: 'Prestations de services',
        ),
        AccountingMap(
          id: 'demo-map-vat-20',
          kind: AccountingMapKind.tax,
          key: 'VAT|FR|taxed|20|1900',
          localId: 'demo-vat-20',
          remoteCode: 'FR_200',
        ),
      ],
    ),
  ],
  deliveries: [
    AccountingDelivery(
      id: 'demo-delivery-invoice',
      targetId: 'pennylane_api',
      connectionId: 'demo-connection-pennylane',
      documentKind: 'invoice',
      documentId: 'demo-invoice-january',
      documentNumber: 'F-${now.year}-0001',
      eventDate: DateTime(now.year, 1, 31),
      payloadSha256: 'b' * 64,
      status: DeliveryStatus.acknowledged,
      remoteId: '48211',
      remoteNumber: 'F-${now.year}-0001',
      remoteState: 'posted',
    ),
    AccountingDelivery(
      id: 'demo-delivery-credit',
      targetId: 'pennylane_api',
      connectionId: 'demo-connection-pennylane',
      documentKind: 'credit_note',
      documentId: 'demo-credit-february',
      documentNumber: 'A-${now.year}-0001',
      eventDate: DateTime(now.year, 2, 14),
      payloadSha256: 'c' * 64,
      status: DeliveryStatus.conflict,
      error: 'no answer after send: timeout',
    ),
  ],
);
