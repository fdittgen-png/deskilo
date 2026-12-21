// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT filing add-ons this build installs live beside the other installed
// capabilities in core/jurisdiction, where the country lookup can read them
// without core importing a feature. The money feature keeps reading them
// through this library.
export '../../../../core/jurisdiction/installed_vat_filings.dart';
