// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the pages say about joining two records: what moves, what stays, what speaks against it and what was used since.
import '../../core/i18n/app_format.dart';
import '../../core/i18n/country_names.dart';
import '../../core/l10n/names_joined.dart';
import '../../core/parties/record_joining.dart';
import '../../features/money/domain/payment_method.dart';
import '../../features/money/presentation/payment_method_labels.dart';
import '../../l10n/app_localizations.dart';

/// A record as the pages name it: its [name], and its [number] where it is known, since two records of one person mostly
/// have the same name.
String recordTag(AppLocalizations l10n, String name, String? number) => [
  if (name.isNotEmpty) name,
  if (number != null && number.isNotEmpty) l10n.recordJoinNumber(number),
].join(', ');

/// What moves with a joining, as one sentence. Kinds this app does not know are counted together.
String recordJoinMovesText(AppLocalizations l10n, Map<String, int> moves) {
  final parts = <String>[];
  var others = 0;
  var all = 0;
  for (final MapEntry(key: kind, value: n) in (moves.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) {
    if (n <= 0) continue;
    all += n;
    recordJoinKinds.contains(kind) ? parts.add(l10n.recordJoinKind(kind, n)) : others += n;
  }
  if (others > 0) parts.add(l10n.recordJoinKind('other', others));
  return parts.isEmpty ? l10n.recordJoinMovesNothing : l10n.recordJoinMoves(namesJoined(l10n, parts), all);
}

/// What stays with the record that goes, a sentence each: its invoices, the classes that are over and what is still open.
List<String> recordJoinStayTexts(AppLocalizations l10n, AppFormat format, RecordJoinWay way) {
  final invoices = way.effect.invoices;
  final open = {
    for (final MapEntry(:key, :value) in (way.open ?? const <String, int>{}).entries)
      if (value != 0) key: value,
  };
  return [
    if (invoices == null) l10n.recordJoinInvoicesNotShown else if (invoices > 0) l10n.recordJoinInvoicesStay(invoices),
    if (way.effect.pastClasses > 0) l10n.recordJoinPastClasses(way.effect.pastClasses),
    if (open.isNotEmpty)
      l10n.recordJoinOpenAmount([
        for (final MapEntry(key: currency, value: cents) in open.entries) format.money(cents, currency: currency),
      ].join(', ')),
  ];
}

/// The [reasons] against a joining, each with what can be done; those this app does not know are one general sentence.
List<String> recordJoinReasonTexts(AppLocalizations l10n, List<String> reasons) => {
  for (final reason in reasons) l10n.recordJoinReason(recordJoinReasons.contains(reason) ? reason : 'other'),
}.toList();

/// What keeps two joined records together: the [tables] something of which was used or changed since.
String recordJoinUsedText(AppLocalizations l10n, List<String> tables) => tables.contains('separated')
    ? l10n.recordSeparateAlready
    : l10n.recordSeparateUsed(namesJoined(
        l10n,
        tables.isEmpty ? [l10n.recordJoinUsed('other')] : {for (final table in tables) l10n.recordJoinUsed(table)},
      ));

/// The name of the detail [field], as the server names it.
String recordFieldLabel(AppLocalizations l10n, String field) => switch (field) {
  'first_name' => l10n.personalInfoFirstName,
  'last_name' => l10n.billingCustomerLastName,
  'company' => l10n.billingCustomerCompany,
  'street' => l10n.billingCustomerStreet,
  'postal_code' => l10n.personalInfoPostalCode,
  'city' => l10n.billingCustomerCity,
  'country_code' => l10n.workspaceCountryLabel,
  'vat_id' => l10n.billingCustomerVatId,
  'legal_id' => l10n.billingCustomerLegalId,
  'email' => l10n.billingCustomerEmail,
  'phone' => l10n.billingCustomerPhone,
  'payment_method' => l10n.billingCustomerPaymentMethod,
  _ => field.replaceAll('_', ' '),
};

/// The [value] of the detail [field] as a person reads it.
String recordFieldValue(AppLocalizations l10n, String field, String value) {
  if (value.isEmpty) return l10n.recordJoinEmpty;
  return switch (field) {
    'country_code' => localizedCountryName(l10n, value),
    'payment_method' => switch (PaymentMethod.fromWire(value)) {
      final method? => paymentMethodLabel(l10n, method),
      null => value,
    },
    _ => value,
  };
}
