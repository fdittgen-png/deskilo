// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an accounting map can stand for: the records of the business. The
// local side of a map is picked from them — a posting role of the issuer's
// chart, a VAT rate, a member, a site or a supplier — and the key a delivery
// reads is derived from the pick, never typed. The server derives the same
// key from the record's id (accounting_map_local_key); [taxMapKey] is the
// one Dart copy of its tax rule, pinned by a test against the server's cases.
//
// Pure Dart.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart'
    show Supplier, SupplierStatus;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show BookRole;
import 'package:meta/meta.dart' show visibleForTesting;

import 'accounting_connection.dart' show AccountingMapKind;
import 'book_chart.dart' show BookAccount, BookMapping;

/// Which list of records a choice belongs to.
enum MapChoiceGroup { chart, rate, member, site, supplier }

/// One record a map can stand for, with the key the delivery reads.
class AccountingMapChoice {
  const AccountingMapChoice({
    required this.localId,
    required this.key,
    required this.group,
    this.name = '',
    this.role,
    this.qualifier,
    this.detail = '',
  });

  /// The record's id: what the server is given.
  final String localId;

  /// The key derived from the record, as the server derives it.
  final String key;
  final MapChoiceGroup group;

  /// The record's own name (rate, member, site, supplier); empty for a role.
  final String name;

  /// The posting role of a chart choice, and its rate group or provider.
  final BookRole? role;
  final String? qualifier;

  /// The account behind a role, `706000 Services`.
  final String detail;
}

/// Every record of the business a map can stand for.
class AccountingMapChoices {
  const AccountingMapChoices({
    this.chart = const [],
    this.rates = const [],
    this.members = const [],
    this.sites = const [],
    this.suppliers = const [],
  });

  final List<AccountingMapChoice> chart;
  final List<AccountingMapChoice> rates;
  final List<AccountingMapChoice> members;
  final List<AccountingMapChoice> sites;
  final List<AccountingMapChoice> suppliers;

  /// The records a map of [kind] can be picked from. An item map stands for
  /// a revenue role, of services or of goods.
  List<AccountingMapChoice> forKind(AccountingMapKind kind) => switch (kind) {
    AccountingMapKind.account => chart,
    AccountingMapKind.item => [
      for (final c in chart)
        if (c.role == BookRole.revenue || c.role == BookRole.revenueGoods) c,
    ],
    AccountingMapKind.tax => rates,
    AccountingMapKind.party => [...members, ...sites, ...suppliers],
  };

  /// The choice a stored map points at, if the record is still offered.
  AccountingMapChoice? find(AccountingMapKind kind, String? localId) {
    if (localId == null) return null;
    for (final c in forKind(kind)) {
      if (c.localId == localId) return c;
    }
    return null;
  }

  /// The choice of any kind for [localId]: how a list names a record that is
  /// no longer offered for picking.
  AccountingMapChoice? named(String? localId) {
    if (localId == null) return null;
    for (final c in [...chart, ...rates, ...members, ...sites, ...suppliers]) {
      if (c.localId == localId) return c;
    }
    return null;
  }
}

/// The tax key of [rate] in a business of [countryCode], as the server
/// derives it (`accounting_tax_key_at`): the scheme, the country, the
/// treatment of the rate's category, its percent without trailing zeros and
/// the year its row starts in.
@visibleForTesting
String taxMapKey(VatRate rate, String countryCode) {
  final treatment = switch (rate.category) {
    'S' => rate.percent > 0 ? 'taxed' : 'zeroRated',
    'Z' => 'zeroRated',
    'E' => 'exempt',
    _ => 'outOfScope',
  };
  final percent = treatment == 'taxed' ? _percentText(rate.percent) : '0';
  final year = int.tryParse(rate.validFrom.split('-').first) ?? 1900;
  return 'VAT|${countryCode.toUpperCase()}|$treatment|$percent|$year';
}

String _percentText(double percent) {
  final text = percent.toString();
  if (!text.contains('.')) return text;
  return text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

/// The posting roles of [issuerSiteId]'s chart a map can stand for: one per
/// role and qualifier, the latest version, with the account behind it.
List<AccountingMapChoice> chartChoices({
  required List<BookMapping> mappings,
  required List<BookAccount> accounts,
  required String issuerSiteId,
}) {
  final latest = <String, BookMapping>{};
  for (final m in mappings) {
    if (m.issuerSiteId != issuerSiteId) continue;
    final key = _roleKey(m);
    final seen = latest[key];
    if (seen == null || m.effectiveFrom.isAfter(seen.effectiveFrom)) {
      latest[key] = m;
    }
  }
  final byId = {for (final a in accounts) a.id: a};
  return [
    for (final e in latest.entries)
      AccountingMapChoice(
        localId: e.value.id,
        key: e.key,
        group: MapChoiceGroup.chart,
        role: e.value.role,
        qualifier: e.value.qualifier,
        detail: _accountText(byId[e.value.accountId]),
      ),
  ]..sort((a, b) => a.key.compareTo(b.key));
}

String _roleKey(BookMapping m) =>
    m.qualifier == null ? m.role.wire : '${m.role.wire}:${m.qualifier}';

String _accountText(BookAccount? a) => a == null ? '' : '${a.code} ${a.name}';

/// The VAT rates in use, each with the key a delivery reads.
List<AccountingMapChoice> rateChoices(List<VatRate> rates, String countryCode) => [
  for (final r in rates)
    if (r.active && r.id.isNotEmpty)
      AccountingMapChoice(
        localId: r.id,
        key: taxMapKey(r, countryCode),
        group: MapChoiceGroup.rate,
        name: r.label,
      ),
];

/// A party of [group]: a member, a site or a supplier.
List<AccountingMapChoice> partyChoices(
  MapChoiceGroup group,
  Map<String, String> names,
) => [
  for (final e in names.entries)
    AccountingMapChoice(
      localId: e.key,
      key: '${group.name}:${e.key}',
      group: group,
      name: e.value,
    ),
];

/// The suppliers still in use, by id and name.
Map<String, String> activeSupplierNames(List<Supplier> suppliers) => {
  for (final s in suppliers)
    if (s.status == SupplierStatus.active) s.id: s.name,
};
