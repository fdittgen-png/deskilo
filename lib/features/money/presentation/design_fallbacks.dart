// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The word that a business's own design was refused and that another one was
// printed in its place. The documents are made without a page to say it on
// (some without a context at all), so they report it here and
// `DesignFallbackNoticeHost` says it on whatever page is open. The reason, with
// its place in the design, stands in the trace.
import 'package:flutter/foundation.dart';

import '../domain/invoice_report.dart';
import 'printed_design.dart';

/// Holds that an own design was not printed, until the person was told.
class DesignFallbacks extends ChangeNotifier {
  bool _held = false;

  /// An own design was refused and another one printed. Every report is passed
  /// on, so that the notice waits for the last document of a batch.
  void add() {
    _held = true;
    notifyListeners();
  }

  /// Whether something is still to be said, and forgets it.
  bool take() {
    final held = _held;
    _held = false;
    return held;
  }
}

/// The app's one holder. App-wide because an invoice is made from its options
/// alone, without a provider scope to ask.
final designFallbacks = DesignFallbacks();

/// Reports that [design] was refused when it is one of the business's own. A
/// refused design that the app ships is no fault of the business's: it stays in
/// the trace and nobody is told about "your design".
void reportRefusedDesign(PrintedDesign design) {
  if (design.own) designFallbacks.add();
}

/// The bands of [design] filled with [data]: the business's own, or the
/// shipped ones where its own do not render, which is reported. The file and
/// the screen both ask here, for an invoice as for each one behind it.
({InvoiceReport report, bool own}) filledBands(BandDesign design, Map<String, Object?> data) {
  if (design.own) {
    final report = renderReportBands(bands: design.bands, data: data);
    if (report != null) return (report: report, own: true);
    designFallbacks.add();
  }
  return (report: renderReportBands(bands: design.shipped, data: data)!, own: false);
}
