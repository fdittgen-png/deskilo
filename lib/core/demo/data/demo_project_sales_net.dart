// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line an entry of a Demo project is on a sales draft, and what an entry with the VAT in its price comes to before
// VAT: what that very line does on an invoice, at the rate and for the customer it would be issued to.
import 'demo_money.dart';
import 'demo_project_overview.dart' show demoProjectQuantity;
import 'money/standalone/demo_standalone_domain.dart' show StandaloneInvoiceCommands, StandaloneLine;
import 'money/standalone/demo_standalone_rules.dart' show demoLineAmounts;

/// What a line of the entry [e] of [project] is called on every document.
String demoProjectLineText(Map<String, Object?> project, Map<String, Object?> e) =>
    '${project['title']} · ${e['label']}';

/// The id of the line of the entry [e] on its draft.
String demoProjectLineId(Map<String, Object?> e) => 'project-line-${e['id']}';

/// The line the entry [e] of [project] is on a sales draft, at its price as it was typed.
StandaloneLine demoProjectLine(Map<String, Object?> project, Map<String, Object?> e) {
  final (code, label, unEce) = switch ((e['kind'], e['unit'])) {
    ('Time', _) => ('hour', 'h', 'HUR'),
    (_, null || 'piece') => ('piece', 'pc', 'C62'),
    (_, final unit) => ('$unit', '$unit', ''),
  };
  return StandaloneLine(
    lineId: demoProjectLineId(e),
    description: demoProjectLineText(project, e),
    quantity: demoProjectQuantity(e),
    unitCode: code,
    unitLabel: label,
    unEceCode: unEce,
    unitPrice: '${e['sell']}',
    grossPrice: e['sell_gross'] == true,
    supply: e['item'] == null ? project['supply'] as String? ?? 'general' : 'goods',
    itemId: e['item'] as String?,
    variantId: e['variant'] as String?,
    vatRateId: project['vat_rate_id'] as String?,
  ).withPlace(project['place_country'] as String?, owes: project['place_vat_reviewed'] == true);
}

/// What the entry [e] of [project], whose price has the VAT in it, comes to before VAT in the smallest unit of [currency],
/// when the business [w] invoices it through [sales]; null where that cannot be reckoned.
int? demoProjectSalesNet(
  String w,
  Map<String, Object?> project,
  Map<String, Object?> e, {
  required String currency,
  required StandaloneInvoiceCommands sales,
}) {
  if (sales is! DemoStandaloneInvoiceCommands) return null;
  final line = demoProjectLine(project, e), money = sales.money;
  final rate = money.vatRates.where((r) => r.id == line.vatRateId).firstOrNull?.percent ?? money.defaultVatPercent;
  final judged = sales.tax.taxOf(w, '${project['customer']}', line);
  return demoLineAmounts(line, judged.vat.category.isEmpty ? rate : 0, currency: currency)?.net;
}
