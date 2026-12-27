// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words and the amounts of the figures of the sites.
import 'package:flutter/widgets.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/site_figures.dart';

/// The name of [figure], as its column is called.
String siteFigureName(AppLocalizations l10n, SiteFigure figure) => switch (figure) {
  SiteFigure.bookings => l10n.calendarKindReservation,
  SiteFigure.rentals => l10n.siteFiguresRentals,
  SiteFigure.classes => l10n.siteFiguresClasses,
  SiteFigure.costs => l10n.siteFiguresCosts,
  SiteFigure.hours => l10n.siteFiguresHours,
  SiteFigure.roomHours => l10n.siteFiguresRoomHours,
  SiteFigure.goods => l10n.siteFiguresGoods,
};

/// What [figure] counts: with or without tax, and by which day.
String siteFigureHelp(AppLocalizations l10n, SiteFigure figure) => switch (figure) {
  SiteFigure.bookings => l10n.siteFiguresBookingsHelp,
  SiteFigure.rentals => l10n.siteFiguresRentalsHelp,
  SiteFigure.classes => l10n.siteFiguresClassesHelp,
  SiteFigure.costs => l10n.siteFiguresCostsHelp,
  SiteFigure.hours => l10n.siteFiguresHoursHelp,
  SiteFigure.roomHours => l10n.siteFiguresRoomHoursHelp,
  SiteFigure.goods => l10n.siteFiguresGoodsHelp,
};

/// Why an amount of [figure] stands at no site.
String siteFigureNoSite(AppLocalizations l10n, SiteFigure figure) => switch (figure) {
  SiteFigure.bookings => l10n.siteFiguresNoSiteBookings,
  SiteFigure.rentals => l10n.siteFiguresNoSiteRentals,
  SiteFigure.classes => l10n.siteFiguresNoSiteClasses,
  SiteFigure.costs => l10n.siteFiguresNoSiteCosts,
  SiteFigure.hours || SiteFigure.roomHours => l10n.siteFiguresNoSiteHours,
  SiteFigure.goods => l10n.siteFiguresNoSiteGoods,
};

/// The name of [site]; a deleted one with the word for it.
String figuredSiteName(AppLocalizations l10n, FiguredSite site) => switch (site) {
  (id: _, name: '', gone: true) => l10n.siteFiguresDeletedUnnamed,
  (id: _, :final name, gone: true) => l10n.siteFiguresDeleted(name),
  _ => site.name,
};

/// What [amountOf] takes out of each currency of [read], one text each and never added. A currency with nothing is left out
/// beside one with something.
List<String> siteFigureAmounts(BuildContext context, SiteFigureRead read, num Function(SiteFigurePart part) amountOf) {
  final format = appFormatOf(context);
  final parts = read.parts.where((p) => amountOf(p).round() != 0).toList();
  return [
    for (final part in parts.isEmpty ? read.parts.take(1) : parts)
      if (part.currency case final currency?)
        format.money(amountOf(part).round(), currency: currency)
      else
        // to two decimals, as the figure of the business is rounded
        context.l10n.siteFiguresHoursAmount(
          format.number((amountOf(part) / Duration.secondsPerHour * _hundredths).round() / _hundredths),
        ),
  ];
}

/// Two decimals.
const _hundredths = 100;
