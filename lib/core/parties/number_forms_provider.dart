// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The forms the VAT numbers of the countries have, as the business that is open states them. Given by lib/app, which knows
// the workspace; a form in core asks here and never imports a feature.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The reference the forms of the numbers stand in; null while none is read, and then nothing is said of a VAT number.
final numberFormsProvider = Provider<TaxReferenceSet?>((ref) => null, name: 'numberFormsProvider');
