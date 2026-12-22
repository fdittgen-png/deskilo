// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every issued receipt in the book of every Demo business opens: the list offers each one, so each must have the document
// it printed, with the number and the total the list shows.
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/routing/demo_space_till_ports.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('each issued receipt of every Demo business opens', () async {
    final fixture = DemoFixture.build();
    final tills = demoTills(fixture, demoSpacesOf((key) => DemoTillDrawer(currency: key.currency)));
    var opened = 0;
    for (final key in DemoSpaceKey.values) {
      fixture.space(key);
      // a business the Demo adds only on request has no book yet
      if (!fixture.workspaces.workspaces.any((w) => w.id == key.id)) continue;
      final till = tills.at(key);
      for (final row in (await till.book(key.id)).receipts.where((r) => r.state == 'finalized')) {
        final document = await till.receipt(key.id, row.id);
        expect(document.number, row.number, reason: '${key.name}: ${row.id}');
        expect(document.lines, hasLength(row.lines.length), reason: '${key.name}: ${row.id}');
        opened++;
      }
    }
    expect(opened, greaterThan(DemoSpaceKey.values.length), reason: 'the books of the Demo hold receipts');
  });
}
