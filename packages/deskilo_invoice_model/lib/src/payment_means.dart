// SPDX-License-Identifier: AGPL-3.0-or-later
import 'einvoice_format.dart';
import 'einvoice_input.dart';

/// How a document says it is paid (BT-81), as the codes of UNTDID 4461 that EN 16931 takes.
enum PaymentMeans {
  /// To the account the document names (BT-84), which this code alone requires.
  creditTransfer('30'),
  card('48'),
  cash('10'),
  cheque('20'),

  /// Through an online payment service: a wallet of any provider.
  onlineService('68');

  const PaymentMeans(this.code);

  /// The UNTDID 4461 code.
  final String code;

  /// The online payment services by the word of the server's list, each with the name its brand writes in every language.
  static const _services = {'paypal': 'PayPal', 'twint': 'TWINT', 'wero': 'Wero', 'lydia': 'Lydia', 'wise': 'Wise'};

  /// The means of [method], a word of the server's list of payment methods; null where it names none of these: no
  /// method, "other", or a word a newer server added. The document then says what it says without a method.
  static PaymentMeans? ofMethod(String method) => switch (method) {
    'bank_transfer' => creditTransfer,
    'card' => card,
    'cash' => cash,
    'cheque' => cheque,
    _ when _services.containsKey(method) => onlineService,
    _ => null,
  };

  /// The name of the online service [method] names, for a format that has no code for it; '' for every other method.
  static String serviceNameOf(String method) => _services[method] ?? '';
}

/// The means the document of [input] states under [profile]: the one its invoice's method names, else a transfer to
/// the account when there is one, else none.
PaymentMeans? paymentMeansOf(EInvoiceInput input, {UblProfile profile = UblProfile.en16931}) {
  final transfer = input.iban.isEmpty ? null : PaymentMeans.creditTransfer;
  return switch (PaymentMeans.ofMethod(input.invoice.paymentMethod)) {
    // the profile asks for the card's own details, which no order holds: its document keeps the transfer
    PaymentMeans.card when profile.asksCardDetails => transfer,
    null || PaymentMeans.creditTransfer => transfer,
    final stated => stated,
  };
}
