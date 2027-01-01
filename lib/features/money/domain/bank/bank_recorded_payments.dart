// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a payment service pays out: the payments recorded by hand a movement holds, and those it could hold, with the
// bills the fee of the service may already stand in. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../payment_method.dart';

/// One payment of a customer, recorded by hand on its day.
@immutable
class RecordedPayment {
  const RecordedPayment({
    required this.id,
    required this.cents,
    required this.paidOn,
    this.payer = '',
    this.method = '',
    this.invoiceNumbers = const [],
  });

  /// One entry of a movement's `recorded_payments` or `recorded_payment_candidates`.
  factory RecordedPayment.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'recorded payment');
    final day = r.dateTime('paid_on');
    return RecordedPayment(
      id: r.string('payment_id'),
      cents: r.integer('amount_cents'),
      paidOn: DateTime.utc(day.year, day.month, day.day),
      payer: r.stringOr('payer'),
      method: r.stringOr('method'),
      invoiceNumbers: [for (final n in r.list('invoice_numbers')) if (n is String) n],
    );
  }

  /// The payment as the customer's account knows it.
  final String id;
  final int cents;

  /// The day the customer paid.
  final DateTime paidOn;

  /// The customer.
  final String payer;

  /// The way it was paid, as the record calls it; empty where the record says none.
  final String method;

  /// The invoices it paid.
  final List<String> invoiceNumbers;

  /// Whether a payment service took it, which pays out later and keeps a fee; a transfer or a cheque arrives itself.
  bool get isOfService => switch (PaymentMethod.fromWire(method)) {
    PaymentMethod.paypal ||
    PaymentMethod.twint ||
    PaymentMethod.card ||
    PaymentMethod.wero ||
    PaymentMethod.lydia ||
    PaymentMethod.wise => true,
    PaymentMethod.bankTransfer || PaymentMethod.cash || PaymentMethod.cheque || PaymentMethod.other || null => false,
  };
}

/// A paid bill for bank charges, in which the fee of a payout may already be in the books.
@immutable
class FeeBill {
  const FeeBill({required this.purchaseId, required this.leftCents, required this.day, this.supplier = '', this.reference = ''});

  /// A movement's `recorded_fee_bill`, or one entry of its `recorded_fee_bill_candidates`.
  factory FeeBill.fromJson(JsonReader r) {
    final day = r.dateTime('day');
    return FeeBill(
      purchaseId: r.string('purchase_id'),
      leftCents: r.integer('left_cents'),
      day: DateTime.utc(day.year, day.month, day.day),
      supplier: r.stringOr('supplier'),
      reference: r.stringOr('reference'),
    );
  }

  final String purchaseId;

  /// What no payout used of it; on a movement that names it, the part that is its fee.
  final int leftCents;
  final DateTime day;
  final String supplier;
  final String reference;
}

/// Everything a movement says of payments recorded by hand; empty from a server that does not know them.
@immutable
class BankRecordedPayments {
  const BankRecordedPayments({
    this.payments = const [],
    this.feeBill,
    this.candidates = const [],
    this.feeBills = const [],
    this.feePercent = 0,
  });

  /// Read from the movement's own row.
  factory BankRecordedPayments.fromJson(JsonReader r) => BankRecordedPayments(
    payments: [for (final x in r.list('recorded_payments')) RecordedPayment.fromJson(x)],
    feeBill: switch (r.objectOrNull('recorded_fee_bill')) {
      null => null,
      final bill => FeeBill.fromJson(bill),
    },
    candidates: [for (final x in r.list('recorded_payment_candidates')) RecordedPayment.fromJson(x)],
    feeBills: [for (final x in r.list('recorded_fee_bill_candidates')) FeeBill.fromJson(JsonReader.of(x, context: 'fee bill'))],
    feePercent: r.intOrNull('payout_fee_percent') ?? 0,
  );

  /// The payments the movement paid out.
  final List<RecordedPayment> payments;

  /// The bill its fee stands in; null where the fee was booked with it, or there was none.
  final FeeBill? feeBill;

  /// The payments no movement brought yet that this one could hold, the oldest first.
  final List<RecordedPayment> candidates;

  /// The paid bills for bank charges around its day.
  final List<FeeBill> feeBills;

  /// Up to which share of the payments a missing part is taken for a fee, when payments are proposed.
  final int feePercent;

  /// Whether the movement is explained by payments recorded by hand.
  bool get carries => payments.isNotEmpty;

  /// What they take of the movement: their sum, less the fee a bill holds.
  int get takenCents => totalCents(payments) - (feeBill?.leftCents ?? 0);

  /// The sum of [payments].
  static int totalCents(Iterable<RecordedPayment> payments) => payments.fold(0, (sum, p) => sum + p.cents);

  /// The bills that can hold a fee of [cents].
  List<FeeBill> billsFor(int cents) => [for (final b in feeBills) if (b.leftCents >= cents) b];

  /// The payments of one service that follow each other and make [cents] with a fee within [feePercent]; empty when none
  /// do or when several choices would: then the person chooses. One payment of exactly [cents] is no payout of a service.
  List<RecordedPayment> proposedFor(int cents) {
    final found = <List<RecordedPayment>>[];
    final services = {for (final p in candidates) if (p.isOfService) p.method};
    for (final service in services) {
      final list = [for (final p in candidates) if (p.method == service) p];
      for (var from = 0; from < list.length; from++) {
        var sum = 0;
        for (var to = from; to < list.length; to++) {
          sum += list[to].cents;
          final fee = sum - cents;
          if (fee < 0 || (fee == 0 && to == from)) continue;
          if (fee * 100 > sum * feePercent) break;
          found.add(list.sublist(from, to + 1));
        }
      }
    }
    return found.length == 1 ? found.single : const [];
  }
}
