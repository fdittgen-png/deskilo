// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_document_model/layout_units.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_report.dart';
import '../report_layout_design_actions.dart' show layoutErrorText;

/// The short name of [band], as the place of a fault: the labels of the designer say what a band is for, too.
@visibleForTesting
String reportBandName(ReportBandPart band, AppLocalizations l10n) => switch (band) {
      ReportBandPart.header => l10n.reportDesignPlaceHeader,
      ReportBandPart.body => l10n.reportDesignPlaceBody,
      ReportBandPart.footer => l10n.reportDesignPlaceFooter,
      ReportBandPart.continuation => l10n.reportDesignPlaceStrip,
    };

/// Where [fault] is and what is wrong there, in one line. A band is no layout, so a placeholder at fault is told in words
/// of its own.
String reportBandFaultText(ReportBandFault fault, AppLocalizations l10n) {
  final refusal = fault.refusal;
  return l10n.reportDesignCauseIn(
    reportBandName(fault.band, l10n),
    refusal.error == LayoutError.liquid ? l10n.reportBandErrorLiquid(refusal.place) : layoutErrorText(l10n, refusal),
  );
}
