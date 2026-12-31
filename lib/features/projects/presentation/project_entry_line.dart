// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line under an entry of a project: its day, what it sells for and how that comes about, what it costs, who does it
// and when it was done.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies, ExactDecimal, ExactQuantity;

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/stock_quantity_text.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/line_unit.dart';
import '../../money/domain/standalone_invoice.dart' show lineUnitPiece;
import '../../money/presentation/standalone/line_unit_text.dart' show freeLineUnitName;
import '../domain/project.dart';
import '../domain/project_amount.dart' show projectAmountText;
import '../domain/project_rules.dart';
import 'project_time_words.dart';
import 'project_words.dart';

/// "12 Dec 2026 · 16 h × €80.00 = €1,280.00 · cost €840.00 (Atelier Plume)" for [e]; [supplier] is the name of who does
/// it, when the person may see it, and [who] says which member does it: "26 Dec 2026 · 09:00 · 1 h · Mia · done on
/// 26 Dec 2026"; a sale with a quantity says it like the hours of a time: "4 pieces × €120.00 = €480.00". A cost from before, which holds the VAT, says so. An entry of a kind this app does not
/// know says its day alone; an event says its place after its hour: what its other values mean is not known.
String projectEntryLine(
  AppLocalizations l10n,
  AppFormat format,
  WorkspaceCalendar? calendar,
  ProjectEntry e,
  String? supplier, {
  String? who,
}) {
  final day = format.isoDay(e.day);
  if (e.kind == ProjectKind.unknown) return day;
  final digits = Currencies.minorDigits(format.currencyCode);
  String total(ExactDecimal price) => projectMoney(format, projectEntryTotal(e, price, digits));
  // a price with the VAT in it says so beside its amount
  String said(String sale) => e.sellGross ? '$sale ${l10n.standaloneInvoiceLineGrossMark}' : sale;
  final time = e.timed ? projectTimeText(l10n, format, e.minutes) : null;
  final cost = switch ((e.costNet, e.cost)) {
    (final net?, _) => l10n.projectsEntryCost(total(net)),
    (_, final gross?) => l10n.projectsEntryCostGross(total(gross)),
    _ => null,
  };
  return [
    day,
    if (e.atTime != null) projectEntryClock(calendar, e),
    ?e.place,
    switch ((time ?? _quantityText(l10n, format, e), e.sell)) {
      (final t?, final price?) => said(l10n.projectsEntrySale(t, projectMoney(format, price), total(price))),
      (final t, final price) => t ?? (price == null ? null : said(total(price))),
    },
    if (cost != null && supplier != null) l10n.projectsEntryCostOf(cost, supplier) else ?cost,
    ?who,
    if (e.doneOn case final on?) l10n.projectsDoneOn(format.isoDay(on)),
  ].nonNulls.join(' · ');
}

/// How much the sale [e] is of, with its unit: "4 pieces"; null for an entry without a quantity.
String? _quantityText(AppLocalizations l10n, AppFormat format, ProjectEntry e) => switch (e.quantity) {
  final quantity? => projectQuantityText(l10n, format, quantity, e.unit),
  null => null,
};

/// "4 pieces" for [quantity] of the unit with the code [of]; without one it counts pieces.
String projectQuantityText(AppLocalizations l10n, AppFormat format, ExactDecimal quantity, String? of) {
  final text = projectAmountText(quantity), unit = of ?? lineUnitPiece;
  final word = freeLineUnitName(l10n, LineUnit(code: unit));
  return stockQuantityText(l10n, ExactQuantity.parse(text), format.quantityText(text), unit, word: word);
}
