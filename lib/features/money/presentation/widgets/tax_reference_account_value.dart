// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The account map value the form of the tax reference stands for. The legal forms a row is for and the type of its account
// have no fields: a new version keeps those of the row it starts from, so a changed number is suggested to the same businesses.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../../../core/ui/form_kit.dart';

/// The `account_map` value of [fields] in [format], started from the value [row].
AccountMapValue accountMapValueOf(FormControllers fields, String format, TaxValue? row) {
  final (legalForms, accountType) = switch (row) {
    AccountMapValue(:final legalForms, :final accountType) => (legalForms, accountType),
    _ => (const <String>[], ''),
  };
  return AccountMapValue(
    format: format,
    role: fields.text('role'),
    account: fields.text('account'),
    taxCode: fields.text('tax_code'),
    label: fields.text('label'),
    legalForms: legalForms,
    accountType: accountType,
  );
}
