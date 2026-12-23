// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4766 -- what a message's references need from money: the invoices with
// where each stands, the member's own ledger, and opening an invoice or a
// payment's month. The workspace reads this contract; money provides it at
// the composition root (lib/app/feature_sheets_wiring.dart). It lives in core
// beside the other feature openers, so neither feature imports the other.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where an invoice stands for a reference: still owed, settled, refunded or
/// cancelled -- money derives it as its archive and open cards do.
enum NoteInvoiceStanding { open, paid, refunded, cancelled }

/// One invoice a message can name, with where it stands.
typedef NoteInvoice = ({Invoice invoice, String customer, NoteInvoiceStanding standing});

/// The money records a message's references read and open.
abstract interface class NoteMoneyRecords {
  /// The business's invoices, each with where it stands.
  Future<List<NoteInvoice>> invoices(WidgetRef ref);

  /// The reading member's own ledger.
  Future<List<LedgerEntry>> myLedger(WidgetRef ref);

  /// Opens invoice [id] as the document it is; says so when it is gone.
  Future<void> openInvoice(BuildContext context, WidgetRef ref, String id);

  /// Opens the payments of month [period] (`YYYY-MM`).
  void openPaymentMonth(BuildContext context, WidgetRef ref, String period);
}

/// Money's records for the messenger; until the composition root wires them,
/// a reference to an invoice or a payment offers and opens nothing.
final noteMoneyRecordsProvider = Provider<NoteMoneyRecords>((ref) => const _NoMoneyRecords());

/// No money wired: nothing to name, nothing to open.
class _NoMoneyRecords implements NoteMoneyRecords {
  const _NoMoneyRecords();

  @override
  Future<List<NoteInvoice>> invoices(WidgetRef ref) async => const [];

  @override
  Future<List<LedgerEntry>> myLedger(WidgetRef ref) async => const [];

  @override
  Future<void> openInvoice(BuildContext context, WidgetRef ref, String id) async {}

  @override
  void openPaymentMonth(BuildContext context, WidgetRef ref, String period) {}
}
