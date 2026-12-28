// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a document gives the sheet that invoices it: its words, its commands and what it asks first. Split from
// invoice_from_document_sheet.dart, which exports it.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/previewed_document.dart';
import '../../domain/quote_conversion.dart';
import '../../domain/quote_deposit.dart';
import '../../providers/payment_term_profile_providers.dart';
import 'invoiced_goods.dart';

/// What the agreed document says on the sheet, in its own words.
@immutable
class InvoiceFromDocumentWords {
  const InvoiceFromDocumentWords({
    required this.title,
    required this.intro,
    required this.agreed,
    required this.differs,
    required this.unreached,
  });

  final String title;
  final String intro;

  /// The total that was agreed, given the formatted amount.
  final String Function(String amount) agreed;
  final String differs;

  /// The word for a check whose answer did not come.
  final String unreached;
}

/// A part in front of the dates, which has to be complete before the invoice is checked.
abstract interface class InvoiceFront {
  /// The fields; [onChanged] makes a checked invoice stale.
  Widget build(BuildContext context, {required bool enabled, required VoidCallback onChanged});

  /// Whether the invoice may be checked; when not, the fields say what is wrong.
  bool complete();

  void dispose();
}

/// The agreed document the sheet invoices: its commands, its words and the keys of its controls.
@immutable
class InvoiceFromDocument {
  const InvoiceFromDocument({
    required this.keys,
    required this.documentId,
    required this.words,
    required this.prepare,
    required this.issue,
    required this.look,
    required this.documentOf,
    required this.refusalText,
    required this.settled,
    required this.terms,
    this.suppliedOn,
    this.front,
    this.serviceDated = true,
    this.deposit,
    required this.goods,
  });

  /// What is said of the document's goods that cross a border, with the buttons that supply what is missing.
  final InvoicedGoods goods;

  /// Reads the deposit that stands on the document, watched while it holds the invoice up; null where none can.
  final QuoteDeposit? Function(WidgetRef ref)? deposit;

  /// What the document asks before its dates; null asks nothing.
  final InvoiceFront? front;

  /// Whether the issuer states a service date; a deposit has none, the server takes today.
  final bool serviceDated;

  /// Reads the day the goods left, proposed as the service date; null, or an answer of null, proposes today.
  final Future<DateTime?> Function(WidgetRef ref)? suppliedOn;

  /// #4862 -- the payment terms the invoice falls due under: the document's named profile and its customer.
  final InvoiceTermsKey terms;

  /// The prefix of every control's key (`quote-convert`, `order-invoice`).
  final String keys;

  /// The quote or the order that is invoiced.
  final String documentId;
  final InvoiceFromDocumentWords Function(AppLocalizations l10n) words;

  /// The invoice draft for the dates, and the real issuer's preview of it.
  final Future<CommandOutcome<QuoteConversionPrep>> Function(
    WidgetRef ref,
    DateTime serviceDate,
    DateTime dueOn,
  )
  prepare;

  /// Issues the checked invoice once under [requestId].
  final Future<CommandOutcome<QuoteConverted>> Function(
    WidgetRef ref,
    QuoteConversionPrep prep,
    String requestId,
  )
  issue;

  /// Reads the document's own record of its invoice: the invoice when there is one, otherwise [unknown] again.
  final Future<CommandOutcome<QuoteConverted>> Function(
    WidgetRef ref,
    CommandOutcome<QuoteConverted> unknown,
  )
  look;

  /// The invoice as one previewed document: the agreed lines, set against the preview.
  final PreviewedDocument Function(QuoteConversionPrep prep) documentOf;

  /// The document's own words for a refusal it knows; null for any other.
  final String? Function(AppLocalizations l10n, Object? cause) refusalText;

  /// Called after every settled answer: the document is read again.
  final void Function(WidgetRef ref) settled;
}
