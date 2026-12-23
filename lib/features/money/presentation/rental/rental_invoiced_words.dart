// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person reads when a rental cannot be invoiced or moved because it is on an invoice already.
import 'package:flutter/widgets.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/rental_invoiced_refusal_from_json.dart';

/// [refusal] in words: which rental, of which day, is on which invoice.
String rentalInvoicedText(BuildContext context, RentalInvoicedRefusal refusal) => context.l10n.rentalOnInvoiceRefused(
  refusal.place,
  // the server names a day of the business's calendar, not an instant to put on a clock
  appFormatOf(context).calendarDay(refusal.day),
  refusal.number,
);
