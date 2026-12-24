// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3294 step 3 — how the sales figures read: the net and the gross beside
// it, the kinds of line by name, the services and the rented rooms, what
// the period cannot know, and how each is computed.
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_sales.dart';
import 'bi_module_section.dart';
import 'bi_notes.dart';

SalesQualityKpi? _kpi(BiMeasure m) => m.detail as SalesQualityKpi?;

/// What changes the meaning of a sales figure, the weightiest first.
List<String> _meaning(BiMeasure m, AppLocalizations l10n) => biMeaning(
  m,
  l10n,
  dash: [if (m.reasons.contains('external_rooms_off')) l10n.biSalesRoomsOff],
  leftOut: [
    if (_kpi(m) case final k? when k.netUnknownLines > 0)
      l10n.biSalesNetUnknown(k.netUnknownLines),
  ],
);

/// The name of a kind of invoice line.
String? _salesKindName(String kind, AppLocalizations l10n) => switch (SalesLineKind.fromWire(kind)) {
  SalesLineKind.subscription => l10n.biSalesKindSubscription,
  SalesLineKind.overage => l10n.biSalesKindOverage,
  SalesLineKind.accessories => l10n.biSalesKindAccessories,
  SalesLineKind.level => l10n.biSalesKindLevel,
  SalesLineKind.office => l10n.biSalesKindOffice,
  SalesLineKind.desk => l10n.biSalesKindDesk,
  SalesLineKind.service => l10n.biSalesKindService,
  SalesLineKind.package => l10n.biSalesKindPackage,
  SalesLineKind.adjustment => l10n.biSalesKindAdjustment,
  SalesLineKind.other => l10n.biSalesKindOther,
};

/// The sales modules' views (#3294 step 3).
final salesModuleViews = <String, BiModuleView>{
  'sales.revenue_by_kind': BiModuleView(
    title: (l10n) => l10n.biSalesKindTitle,
    value: biMoneyCell,
    basis: (m, l10n, locale) => m.unknown
        ? ''
        : switch (_kpi(m)) {
            final k? => l10n.biSalesKindBasis(
              biMoneyCell(k.grossMinor, locale, k.currency),
              '${k.lines}',
              '${k.invoices}',
            ),
            null => '',
          },
    note: (m, l10n, locale) => _meaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _meaning(m, l10n).skip(1).toList(),
    details: (m, l10n, format) => [l10n.biSalesKindDefinition],
    rowLabel: (row, l10n, locale) => _salesKindName(row.key, l10n),
  ),
  'sales.revenue_by_service': BiModuleView(
    title: (l10n) => l10n.biSalesServiceTitle,
    value: biMoneyCell,
    basis: (m, l10n, locale) => switch (_kpi(m)) {
      final k? => l10n.biSalesServiceBasis(k.serviceCount),
      null => '',
    },
    note: (m, l10n, locale) => _meaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _meaning(m, l10n).skip(1).toList(),
    details: (m, l10n, format) => [l10n.biSalesServiceDefinition],
    rowLabel: (row, l10n, locale) =>
        row.label == null ? l10n.biSalesNoDescription : null,
  ),
  'sales.room_margin': BiModuleView(
    title: (l10n) => l10n.biSalesRoomTitle,
    value: biMoneyCell,
    basis: (m, l10n, locale) => m.unknown
        ? ''
        : switch (_kpi(m)?.rooms) {
            final r? => l10n.biSalesRoomBasis(
              biMoneyCell(r.chargesMinor, locale, _kpi(m)!.currency),
              biMoneyCell(r.costMinor, locale, _kpi(m)!.currency),
              l10n.biCountBookings(r.uses),
              l10n.biCountRooms(r.rooms),
            ),
            null => '',
          },
    note: (m, l10n, locale) => _meaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _meaning(m, l10n).skip(1).toList(),
    details: (m, l10n, format) => switch (_kpi(m)) {
      final k? => [
        l10n.biSalesRoomDefinition,
        if (!m.unknown)
          for (final room in k.rooms?.rows ?? const <RoomMargin>[])
            l10n.biSalesRoomLine(
              room.name,
              biMoneyCell(room.chargesMinor, format.locale, k.currency),
              biMoneyCell(room.costMinor, format.locale, k.currency),
              l10n.biCountBookings(room.uses),
            ),
      ],
      null => const [],
    },
  ),
};
