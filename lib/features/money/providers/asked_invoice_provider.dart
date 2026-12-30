// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Show this invoice in my finances", asked once by another page. The page of my finances is kept while another one is
// open, so an address alone does not reach it a second time; it takes the question and answers it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The invoice somebody asked to see, and the business it is of.
typedef AskedInvoice = ({String workspaceId, String invoiceId});

/// Holds the invoice that was asked for until my finances take it.
class _AskedInvoiceController extends Notifier<AskedInvoice?> {
  @override
  AskedInvoice? build() => null;

  /// Asks my finances to show [invoice].
  void ask(AskedInvoice invoice) => state = invoice;

  /// The invoice that was asked for, which is then no longer asked for; null when there is none.
  AskedInvoice? take() {
    final asked = state;
    if (asked != null) state = null;
    return asked;
  }
}

/// The invoice my finances are asked to show, until they show it.
final askedInvoiceProvider = NotifierProvider<_AskedInvoiceController, AskedInvoice?>(
  _AskedInvoiceController.new,
  name: 'askedInvoiceProvider',
);
