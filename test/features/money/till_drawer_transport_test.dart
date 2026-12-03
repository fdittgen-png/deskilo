// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4368 -- what opens a till's cash drawer: one choice per till, so a printer never kicks a drawer the till gives to its
// board or to nobody; a till that names none leaves it to the device's printer, as before.
import 'package:deskilo/features/money/domain/till_drawer_transport.dart';
import 'package:deskilo/features/money/domain/till_printer_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const withDrawer = TillPrinterSettings(host: '192.168.1.40', drawer: true);
  const noDrawer = TillPrinterSettings(host: '192.168.1.40');

  test('the printer opens the drawer of a till that names it, or names nothing, when the drawer hangs on it', () {
    expect(printerOpensDrawer(TillDrawerTransport.printer, withDrawer), isTrue);
    expect(printerOpensDrawer(null, withDrawer), isTrue);
    expect(
      printerOpensDrawer(TillDrawerTransport.printer, noDrawer),
      isFalse,
      reason: 'no drawer on this printer',
    );
    expect(
      printerOpensDrawer(null, const TillPrinterSettings(drawer: true)),
      isFalse,
      reason: 'no printer named',
    );
  });

  test(
    'never the drawer of a till that gives it to its board or to nobody',
    () {
      expect(
        printerOpensDrawer(TillDrawerTransport.terminal, withDrawer),
        isFalse,
      );
      expect(printerOpensDrawer(TillDrawerTransport.none, withDrawer), isFalse);
    },
  );

  test("a till's sheet offers nothing always, the printer and the board only with their feature", () {
    expect(drawerTransportsOffered(printer: false, terminal: false), [
      TillDrawerTransport.none,
    ]);
    expect(
      drawerTransportsOffered(printer: true, terminal: true),
      TillDrawerTransport.values,
    );
    expect(drawerTransportsOffered(printer: false, terminal: true), [
      TillDrawerTransport.none,
      TillDrawerTransport.terminal,
    ]);
  });

  test(
    'a transport is read by its name, and an unknown one is none of these',
    () {
      expect(TillDrawerTransport.of('terminal'), TillDrawerTransport.terminal);
      expect(TillDrawerTransport.of('gpio'), isNull);
      expect(TillDrawerTransport.of(null), isNull);
    },
  );
}
