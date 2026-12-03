// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4368 (1063) -- what opens a till's cash drawer: one choice per till, so a drawer never answers two masters. A till
// without one leaves it to the device's own printer setting, as before.
import 'till_printer_settings.dart';

enum TillDrawerTransport {
  /// No drawer opens by itself, from any printer or board.
  none,

  /// The drawer hangs on the till's receipt printer, which kicks it open after a cash sale.
  printer,

  /// The drawer hangs on the till's board; no printer kicks it.
  terminal;

  /// The transport named [name], or null for none or a name this app does not know.
  static TillDrawerTransport? of(String? name) =>
      values.where((t) => t.name == name).firstOrNull;
}

/// Whether this device's printer opens the drawer of a till that says [transport]: only a till that leaves it to the
/// device, or names the printer, and only a printer that is set up with the drawer on it.
bool printerOpensDrawer(
  TillDrawerTransport? transport,
  TillPrinterSettings settings,
) =>
    (transport == null || transport == TillDrawerTransport.printer) &&
    settings.configured &&
    settings.drawer;

/// The transports a till's sheet offers when the business sells with a receipt printer ([printer]) and with till boards
/// ([terminal]): none always, each other one only with its feature.
List<TillDrawerTransport> drawerTransportsOffered({required bool printer, required bool terminal}) => [
  TillDrawerTransport.none,
  if (printer) TillDrawerTransport.printer,
  if (terminal) TillDrawerTransport.terminal,
];
