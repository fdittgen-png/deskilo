// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a value stands on the page of the settings values: in the section a shopkeeper looks for it, whatever the
// registry's own group is. What only tunes the program is the last section, "Technical".
import 'package:flutter/material.dart';

import '../../../core/settings/setting_group.dart';
import '../../../core/settings/settings.dart';
import '../../../core/text/collation.dart';
import '../../../l10n/app_localizations.dart';
import 'search_words.dart';
import 'settings_labels.dart';

/// The sections of the settings values, in the order of use.
enum SettingSection {
  money(Icons.payments_outlined),
  bookings(Icons.event_available_outlined),
  sessions(Icons.groups_outlined),
  till(Icons.point_of_sale_outlined),
  goods(Icons.inventory_2_outlined),
  people(Icons.forum_outlined),
  business(Icons.storefront_outlined),
  reports(Icons.insights_outlined),
  security(Icons.shield_outlined),
  technical(Icons.build_outlined);

  const SettingSection(this.icon);

  /// Its sign in the list of the sections.
  final IconData icon;

  /// Its name for the reader.
  String title(AppLocalizations l10n) => switch (this) {
    money => l10n.meMoneyTitle,
    bookings => l10n.calendarKindReservation,
    sessions => l10n.settingSectionSessions,
    till => l10n.devicePairingTillPick,
    goods => l10n.stockColGoods,
    people => l10n.settingSectionPeople,
    business => l10n.uxWorkspaceBusiness,
    reports => l10n.deploymentKindReports,
    security => l10n.settingSectionSecurity,
    technical => l10n.settingSectionTechnical,
  };
}

/// The small headings inside [SettingSection.sessions], in their order.
enum SessionSettingPart {
  classes,
  appointments,
  rooms,
  fees;

  /// Its heading for the reader.
  String title(AppLocalizations l10n) => switch (this) {
    classes => l10n.calendarBoardSessions,
    appointments => l10n.lexiconWordAppointments,
    rooms => l10n.biSalesKindOffice,
    fees => l10n.settingPartFees,
  };

  /// The part the setting [key] of the classes, appointments and rooms belongs to.
  static SessionSettingPart of(String key) => switch (key) {
    'sessions.kept_deposit_treatment' => appointments,
    _ when key.startsWith('sessions.appointment_') => appointments,
    _ when key.startsWith('sessions.room_') => rooms,
    _ when key.startsWith('sessions.fee_') => fees,
    _ => classes,
  };
}

/// The values of a business that only tune the program.
const _technicalKeys = {
  'assets.valuation_max_rows',
  'bi.batch_max_requests',
  'bi.batch_time_budget_ms',
  'bi.detail_page_size',
  'bi.report_max_bytes',
  'bi.report_max_pages',
  'bi.report_max_visuals',
  'counter.layout_max_cells',
  'counter.terminal_pair_attempts',
  'counter.terminal_pair_minutes',
  'messaging.inbox_sweep_interval_seconds',
  'presence.resync_after_away_minutes',
  'sessions.request_message_max',
  'stock.tag_read_max_tags',
};

/// The units in which an installation counts its own work.
const _technicalUnits = {'rows', 'bytes', 'attempts', 'requests', 'cells', 'spans', 'milliseconds', 'seconds'};

/// The first word of a key, and the section its values stand in.
const _sectionOfPrefix = {
  'billing': SettingSection.money,
  'dunning': SettingSection.money,
  'vat': SettingSection.money,
  'purchase': SettingSection.money,
  'quotes': SettingSection.money,
  'sales': SettingSection.money,
  'bank': SettingSection.money,
  'payments': SettingSection.money,
  'retention': SettingSection.money,
  'booking': SettingSection.bookings,
  'calendar': SettingSection.bookings,
  'kiosk': SettingSection.bookings,
  'sessions': SettingSection.sessions,
  'counter': SettingSection.till,
  'stock': SettingSection.goods,
  'assets': SettingSection.goods,
  'messaging': SettingSection.people,
  'presence': SettingSection.people,
  'directory': SettingSection.people,
  'personal': SettingSection.people,
  'business': SettingSection.business,
  'menu': SettingSection.business,
  'client_records': SettingSection.business,
  'locale': SettingSection.business,
  'workspace': SettingSection.business,
  'bi': SettingSection.reports,
  'kpi': SettingSection.reports,
  'reports': SettingSection.reports,
  'security': SettingSection.security,
  'privacy': SettingSection.security,
  'records': SettingSection.security,
  'readiness': SettingSection.security,
  'identity': SettingSection.security,
  'federation': SettingSection.security,
  'mcp': SettingSection.security,
};

/// Whether [d], a value of the installation alone, only tunes the program.
bool _tunesInstallation(SettingDefinition d) =>
    _technicalUnits.contains(d.unit) ||
    const {'apps', 'trace', 'federation', 'identity'}.contains(d.key.split('.').first) ||
    d.key.contains('poll') ||
    d.key.contains('page_size');

/// The section [d] stands in: by its key, then by the first word of the key, then by the group the registry gives it.
/// Every setting has one, also a setting this version of the app does not know.
SettingSection settingSectionOf(SettingDefinition d) {
  if (_technicalKeys.contains(d.key)) return SettingSection.technical;
  if (!d.allows(SettingScope.workspace) && _tunesInstallation(d)) return SettingSection.technical;
  return _sectionOfPrefix[d.key.split('.').first] ??
      switch (SettingGroup.fromWire(d.group)) {
        SettingGroup.billing || SettingGroup.dunning || SettingGroup.vat => SettingSection.money,
        SettingGroup.booking || SettingGroup.calendar => SettingSection.bookings,
        SettingGroup.messaging || SettingGroup.presence || SettingGroup.directory || SettingGroup.personal => SettingSection.people,
        SettingGroup.kpi => SettingSection.reports,
        SettingGroup.security || SettingGroup.records || SettingGroup.readiness => SettingSection.security,
        SettingGroup.compatibility || SettingGroup.diagnostics => SettingSection.technical,
        SettingGroup.business || SettingGroup.region || SettingGroup.unknown => SettingSection.business,
      };
}

/// What a filter and the search read of [d] beside its name: what it does, its section, its group and the everyday
/// words that lead to it.
Iterable<String?> settingSearchTexts(AppLocalizations l10n, SettingDefinition d) => [
  settingHint(l10n, d.key),
  settingSectionOf(d).title(l10n),
  settingGroupLabel(l10n, d.group),
  settingWords(l10n, d.key),
];

/// [definitions] in the order a list shows them: by their name.
List<SettingDefinition> settingsByName(AppLocalizations l10n, Iterable<SettingDefinition> definitions) =>
    [...definitions]..sort(
      (a, b) => compareNames(settingLabel(l10n, a.key), settingLabel(l10n, b.key)),
    );
