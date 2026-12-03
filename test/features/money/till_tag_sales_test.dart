// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4372 -- the till reads tags. Where the business asked for it (counterTagSales), a tag on a batch rings up one of its
// item from that batch, a second read one more on the same line; the phone's NFC reader sits beside the scan field and
// a tag it reads goes where a scanned code goes. Without the feature, a batch tag names nothing and no reader is there.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/till_scan.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/domain/stock_code_resolver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _apples = ScannedItem(id: 'demo-item-apples', name: 'Apples', unit: 'kg');

const _crate = StockCodeResolution(
  kind: ScannedKind.tag,
  code: 'E2801160600002054AF3E0A1',
  item: _apples,
  tagBound: true,
  tagOwnerKind: 'lot',
  lotId: 'demo-lot-apples-1',
  lotCode: 'APL-07',
);

void main() {
  test('a tag on a batch rings up one of its item from that batch, only where the till reads tags', () {
    expect(
      tillScanOf(_crate, lotTags: true),
      isA<TillScanLot>()
          .having((s) => s.key.id, 'item', 'demo-item-apples')
          .having((s) => s.lotId, 'lot', 'demo-lot-apples-1')
          .having((s) => s.lotCode, 'code', 'APL-07'),
    );
    expect(
      tillScanOf(_crate),
      isA<TillScanUnknown>(),
      reason: 'without the feature a batch tag names nothing',
    );
  });

  test('two reads of one batch tag are one line of two from that batch; another batch is a line of its own', () async {
    final session = TillSession(
      port: DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20),
      workspaceId: 'ws-1',
    );
    const lot = TillLot(id: 'demo-lot-apples-1', code: 'APL-07', quantity: '');
    const other = TillLot(
      id: 'demo-lot-apples-2',
      code: 'APL-08',
      quantity: '',
    );
    await session.addLot(
      itemId: 'demo-item-apples',
      name: 'Apples',
      unit: 'kg',
      lot: lot,
    );
    await session.addLot(
      itemId: 'demo-item-apples',
      name: 'Apples',
      unit: 'kg',
      lot: lot,
    );
    await session.addLot(
      itemId: 'demo-item-apples',
      name: 'Apples',
      unit: 'kg',
      lot: other,
    );
    final lines = session.state.value.lines;
    expect(
      [for (final l in lines) '${l.lot?.code} ${l.quantity}'],
      ['APL-07 2', 'APL-08 1'],
    );
  });

  for (final size in const [Size(1024, 768), Size(1440, 900)]) {
    testWidgets(
      'at ${size.width.toInt()} the tag reader sits beside the scan field and its tag goes where a code goes',
      (tester) async {
        final scanned = <String>[];
        await pumpApp(
          tester,
          Scaffold(
            body: TillScanField(onScan: (code) async => scanned.add(code)),
          ),
          size: size,
          overrides: [
            ...standardTestOverrides(),
            tillTagReaderProvider.overrideWithValue(
              (onTag) => TextButton(
                key: const ValueKey('fake-nfc'),
                onPressed: () => onTag('04a1b2c3d4e5f6'),
                child: const Text('NFC'),
              ),
            ),
          ],
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('fake-nfc')));
        await tester.pump();
        expect(scanned, ['04a1b2c3d4e5f6']);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'at ${size.width.toInt()} without the feature no tag reader is there',
      (tester) async {
        await pumpApp(
          tester,
          Scaffold(body: TillScanField(onScan: (code) async {})),
          size: size,
          overrides: [...standardTestOverrides()],
        );
        await tester.pump();
        expect(find.byKey(const ValueKey('fake-nfc')), findsNothing);
        expect(find.byKey(const ValueKey('till-scan')), findsOneWidget);
      },
    );
  }
}
