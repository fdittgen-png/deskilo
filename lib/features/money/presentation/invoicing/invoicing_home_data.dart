// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the invoicing home shows, as one value (moved out of
// invoicing_home.dart).
import 'package:flutter/material.dart';

import '../../application/customer_rentals.dart';
import '../../application/receivables.dart';
import '../../application/receivables_answers.dart';
import 'invoicing_home.dart' show InvoicingSource;

/// What the home shows: the receivables on [today], the month [toInvoice],
/// the payments [received], the reminder [mode] and the sources that
/// [failed]. [currency] is the workspace's (what an empty card says in).
@immutable
class InvoicingHomeData {
  const InvoicingHomeData({
    required this.receivables,
    required this.today,
    required this.month,
    required this.currency,
    required this.mode,
    this.toInvoice = const [],
    this.toInvoicePartial = false,
    this.toInvoiceMonth = '',
    this.received = const [],
    this.paymentsShown = true,
    this.failed = const {},
    this.holdsUnassigned = const {},
    this.creditsKnown = true,
    this.listRead = true,
    this.originalsToKeep = 0,
    this.notIssued = 0,
    this.notThrough = 0,
    this.rentals = const [],
  });

  final List<Receivable> receivables;
  final DateTime today;

  /// The current month in words ("November").
  final String month;

  /// The month still to invoice in words ("October").
  final String toInvoiceMonth;
  final String currency;
  final ReminderMode mode;
  final List<ToInvoice> toInvoice;

  /// #4946 -- some customers of the month could not be read: [toInvoice] holds those that were, usable beside the
  /// named gap ([failed] names it), and is no complete list of the month.
  final bool toInvoicePartial;
  final List<ReceivedPayment> received;

  /// Whether the person reads the payments of the business; without that right the month shows no figure of them.
  final bool paymentsShown;
  final Set<InvoicingSource> failed;

  /// The customers who hold money received and not assigned
  /// (`holdsUnassignedMoney`): matched first, never reminded.
  final Set<String> holdsUnassigned;

  /// Whether the customers' credits were read. Until then nobody is known
  /// to hold money, so no reminder is offered and "Share reminders by
  /// hand" says it is checking the received payments.
  final bool creditsKnown;

  /// Whether everything the list is read from has answered: only then are its customers and invoices counted.
  final bool listRead;

  /// #3853 — how many issued invoices wait for their original to be kept,
  /// for someone who may keep them.
  final int originalsToKeep;

  /// How many invoices the runs could not issue, without those the month to invoice already counts.
  final int notIssued;

  /// How many planned expenses and runs did not go through.
  final int notThrough;

  /// The customers with rentals to invoice, each one entry of "To do"; empty also while they could not be read
  /// ([rentalsUnread]).
  final List<CustomerRentals> rentals;

  /// Whether the rentals to invoice could not be read: "To do" is then never said to be done.
  bool get rentalsUnread => failed.contains(InvoicingSource.rentals);

  /// How many entries "To do" holds: the kinds of work and the customers with rentals to invoice.
  int get todoCount => todos.length + rentals.length;

  /// The "To do" entries of the home, as its To do card counts them: the
  /// month's members read so far beside a named gap, none of them when the
  /// whole month could not be read. What needs you reads the same rule, so
  /// the two never count differently.
  List<Todo> get todos => todoOf(
    receivables,
    toInvoice: failed.contains(InvoicingSource.toInvoice) && !toInvoicePartial
        ? const []
        : toInvoice,
    mode: mode,
    holdsUnassigned: holdsUnassigned,
    originalsToKeep: originalsToKeep,
    runs: (notIssued: notIssued, notThrough: notThrough),
  );
}
