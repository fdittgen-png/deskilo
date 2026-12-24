// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_report.dart';

/// The name the designer shows for [band]; the strip of page 2 is on no page of the designer and is named by its place.
@visibleForTesting
String reportBandName(ReportBandPart band, AppLocalizations l10n) => switch (band) {
      ReportBandPart.header => l10n.invoiceTemplateHeaderLabel,
      ReportBandPart.body => l10n.invoiceTemplateBodyLabel,
      ReportBandPart.footer => l10n.invoiceTemplateFooterLabel,
      ReportBandPart.continuation => l10n.reportDesignerStripLabel,
    };

/// Where [fault] is and what the template engine says about it, in one line.
String reportBandFaultText(ReportBandFault fault, AppLocalizations l10n) =>
    l10n.reportDesignerBandFault(reportBandName(fault.band, l10n), fault.reason);
