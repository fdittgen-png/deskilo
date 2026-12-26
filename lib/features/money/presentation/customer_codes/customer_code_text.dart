// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a customer's code: its kind, its unit, the line a card shows and why it was refused.
import '../../../../core/failure/problem_report.dart' show causeUnknown;
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_item_code.dart';
import '../../domain/line_unit.dart';
import '../standalone/line_unit_text.dart' show lineUnitName;

/// What [kind] is called.
String customerCodeKindText(AppLocalizations l10n, CustomerCodeKind kind) => switch (kind) {
  CustomerCodeKind.barcode => l10n.stockItemFactBarcode,
  CustomerCodeKind.rfid => l10n.customerCodeKindRfid,
  CustomerCodeKind.reference => l10n.customerCodeKindReference,
  CustomerCodeKind.unknown => l10n.customerCodeKindUnknown,
};

/// The unit [code] as the business calls it in [units].
String customerCodeUnitText(AppLocalizations l10n, List<LineUnit> units, String code) =>
    lineUnitName(l10n, code: code, label: units.where((u) => u.code == code).firstOrNull?.label);

/// Why the field of a code of [kind] was refused; [preferred] is the code that is the preferred one now.
String customerCodeReasonText(
  AppLocalizations l10n,
  CustomerCodeReason reason, {
  CustomerCodeKind? kind,
  String? preferred,
}) => switch (reason) {
  CustomerCodeReason.codeDuplicate => l10n.customerCodeReasonDuplicate,
  CustomerCodeReason.preferredTwice =>
    preferred == null ? l10n.customerCodeReasonPreferredOther : l10n.customerCodeReasonPreferredTwice(preferred),
  CustomerCodeReason.needsPreferred => l10n.customerCodeReasonNeedsPreferred,
  CustomerCodeReason.unknownReference => l10n.customerCodeReasonCustomer,
  CustomerCodeReason.itemForeign => l10n.customerCodeReasonItem,
  CustomerCodeReason.variantUnknown => l10n.customerCodeReasonVariant,
  CustomerCodeReason.unitNotOfItem => l10n.customerCodeReasonUnit,
  CustomerCodeReason.codeMalformed =>
    kind == CustomerCodeKind.rfid ? l10n.customerCodeReasonRfid : l10n.customerCodeReasonLength,
  CustomerCodeReason.unknown => l10n.customerCodeNotSaved,
};

/// Why a code was not saved, in one sentence.
String customerCodeProblemText(AppLocalizations l10n, Object error) => switch (error) {
  CustomerCodeRefused(:final reason) => customerCodeReasonText(l10n, reason),
  CustomerCodeStale() => l10n.customerCodeStale,
  CustomerCodeGone() => l10n.customerCodeGone,
  CustomerCodesOff() => l10n.customerCodesOff,
  CustomerCodesDenied() => l10n.customerCodesDenied,
  _ => causeUnknown(l10n, l10n.customerCodeNotSaved),
};
