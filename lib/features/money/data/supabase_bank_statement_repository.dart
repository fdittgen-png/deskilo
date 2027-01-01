// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';


import '../../../core/trace/trace_logger.dart';
import '../domain/bank/bank_records.dart';
import '../domain/bank/bank_statement.dart';
import 'bank_rows.dart';
import 'supabase_bank_account_repository.dart' show bankAccountRefusalOf;

/// The bank statements (`bank_statements`, `bank_statement_lines`) through
/// their RPCs. Every call checks the bankImport flag and the caller's
/// right on the server.
class SupabaseBankStatementRepository implements BankStatementRepository {
  const SupabaseBankStatementRepository(this._client);

  final SupabaseClient _client;

  /// A write's answer: the line's status, or null when it is one this
  /// build does not know (#3913) — the write was done; the caller reads the
  /// list again.
  Future<BankLineStatus?> _status(
    String fn,
    Map<String, Object?> params,
  ) async {
    final row = await _client.rpc<Object?>(fn, params: params);
    return BankLineStatus.fromWire(
      row is Map ? row['status'] as String? : null,
    );
  }


  @override
  Future<List<StoredBankStatement>> fetchStatements(String workspaceId) async {
    final rows = await _client.rpc<Object?>(
      'bank_statements_v1',
      params: {'p_workspace_id': workspaceId},
    );
    return readableBankRows(
      rows,
      StoredBankStatement.fromJson,
      area: bankStatementsArea(workspaceId),
      key: workspaceId,
      what: 'format',
    );
  }

  @override
  Future<List<StoredBankLine>> fetchLines(String statementId) async {
    final rows = await _client.rpc<Object?>(
      'bank_statement_lines_v1',
      params: {'p_statement_id': statementId},
    );
    return readableBankRows(
      rows,
      StoredBankLine.fromJson,
      area: bankLinesArea(statementId),
      key: statementId,
      what: 'status',
    );
  }

  /// #2380 — the bucket of the originals (0621); the path is
  /// `<workspace_id>/<sha256>`, as its storage policies require.
  static const _originals = 'bank-statements';

  @override
  Future<void> storeOriginal(
    String workspaceId, {
    required String sourceSha256,
    required List<int> bytes,
  }) async {
    try {
      await _client.storage
          .from(_originals)
          .uploadBinary(
            '$workspaceId/$sourceSha256',
            Uint8List.fromList(bytes),
            fileOptions: const FileOptions(
              contentType: 'application/octet-stream',
            ),
          );
    } on StorageException catch (e, st) {
      // The same digest is the same file: kept already (a repeated import,
      // or one whose import failed after its upload).
      if (e.statusCode == '409' || e.message.contains('exists')) return;
      // trace-exempt: the import command reports the failure.
      Error.throwWithStackTrace(e, st);
    }
  }

  @override
  Future<Uint8List> fetchOriginal(
    String workspaceId,
    String sourceSha256,
  ) async {
    try {
      return await _client.storage
          .from(_originals)
          .download('$workspaceId/$sourceSha256');
    } on StorageException catch (e, st) {
      if (e.statusCode == '404') {
        Error.throwWithStackTrace(const BankOriginalUnavailable(), st);
      }
      rethrow;
    }
  }

  @override
  Future<BankImportResult> importStatement(
    String workspaceId, {
    required BankStatement statement,
    required String sourceSha256,
    required String fileName,
    String? bankAccountId,
  }) async {
    try {
      return await _import(workspaceId, statement: statement, sourceSha256: sourceSha256, fileName: fileName, bankAccountId: bankAccountId);
    } on Object catch (e, st) {
      // #4496 -- no account picked, another account's file, another currency: said as such
      final refused = bankAccountRefusalOf(e);
      if (refused == null) rethrow;
      TraceLogger.instance.log(TraceLevel.info, 'money', 'a bank statement import refused for its account', error: e, stackTrace: st);
      Error.throwWithStackTrace(refused, st);
    }
  }

  Future<BankImportResult> _import(
    String workspaceId, {
    required BankStatement statement,
    required String sourceSha256,
    required String fileName,
    String? bankAccountId,
  }) async => BankImportResult.fromJson(
    await _client.rpc<Object?>(
      bankAccountId == null ? 'import_bank_statement_v1' : 'import_bank_statement_v2',
      params: {
        'p_workspace_id': workspaceId,
        'p_bank_account_id': ?bankAccountId,
        'p_statement': {
          'format': statement.format.name,
          'account': statement.account,
          'currency': statement.currency,
          'statement_ref': statement.statementId,
          'source_sha256': sourceSha256,
          'file_name': fileName,
          'opening_cents': statement.openingCents,
          'closing_cents': statement.closingCents,
        },
        'p_lines': [for (final l in statement.lines) l.toJson()],
      },
    ),
  );

  @override
  Future<BankLineStatus?> matchLine(
    String lineId, {
    required String invoiceId,
    required MatchResolution resolution,
    required String note,
  }) => _status('match_bank_line_v1', {
    'p_line_id': lineId,
    'p_invoice_id': invoiceId,
    'p_resolution': resolution.wire,
    'p_note': note,
  });

  @override
  Future<BankLineStatus?> reviewLine(String lineId, {required bool duplicate}) =>
      _status('review_bank_line_v1', {
        'p_line_id': lineId,
        'p_duplicate': duplicate,
      });

  @override
  Future<BankLineStatus?> reconcileOut(
    String lineId, {
    required String outgoingPaymentId,
  }) => _status('reconcile_bank_line_out_v1', {
    'p_line_id': lineId,
    'p_outgoing_payment_id': outgoingPaymentId,
  });

  @override
  Future<BankLineStatus?> unreconcileOut(
    String lineId, {
    required String reason,
    required String requestId,
    String? paymentId,
  }) => _status('unreconcile_bank_line_out_v1', {
    'p_line_id': lineId,
    'p_reason': reason,
    'p_request_id': requestId,
    // #5202 -- the four-parameter overload only when a payment is named.
    'p_outgoing_payment_id': ?paymentId,
  });

  @override
  Future<BankLineStatus?> unmatchIn(
    String lineId, {
    required String reason,
    required String requestId,
  }) => _status('unmatch_bank_line_in_v1', {
    'p_line_id': lineId,
    'p_reason': reason,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> allocateLine(
    String lineId, {
    required List<BankSplitPart> parts,
    required String note,
    required String requestId,
  }) => _status('allocate_bank_line_v1', {
    'p_line_id': lineId,
    'p_allocations': [
      for (final p in parts) {'invoice_id': p.invoiceId, 'amount_cents': p.amountCents, 'due_cents': p.dueCents},
    ],
    'p_note': note,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> unallocateLine(
    String lineId, {
    required String invoiceId,
    required String reason,
    required String requestId,
  }) => _status('unallocate_bank_line_v1', {
    'p_line_id': lineId,
    'p_invoice_id': invoiceId,
    'p_reason': reason,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> takeAsPayment(
    String lineId, {
    required String memberId,
    required String requestId,
  }) => _status('take_bank_line_payment_v1', {
    'p_line_id': lineId,
    'p_member_id': memberId,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> payBill(
    String lineId, {
    required BillCandidate bill,
    required String requestId,
  }) => _status('pay_bill_from_bank_line_v1', {
    'p_line_id': lineId,
    'p_obligation_id': bill.obligationId,
    'p_revision': bill.revision,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> reverseBillPayment(
    String lineId, {
    required String reason,
    required String requestId,
    String? paymentId,
  }) => _status('reverse_bank_line_bill_payment_v1', {
    'p_line_id': lineId,
    'p_reason': reason,
    'p_request_id': requestId,
    'p_outgoing_payment_id': ?paymentId,
  });

  @override
  Future<BankLineStatus?> linkPayout(
    String lineId, {
    required String payoutId,
    required String requestId,
  }) => _status('link_bank_line_payout_v1', {
    'p_line_id': lineId,
    'p_payout_id': payoutId,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> bookLine(
    String lineId, {
    required String note,
    required String requestId,
    String? categoryId,
    String? vatRateId,
    int? feeCents,
  }) => _status('book_bank_line_v1', {
    'p_line_id': lineId,
    'p_category_id': categoryId,
    'p_vat_rate_id': vatRateId,
    'p_note': note,
    'p_request_id': requestId,
    'p_fee_cents': feeCents,
  });

  @override
  Future<BankLineStatus?> bookOwnMoney(String lineId, {required String note, required String requestId}) => _status(
    'book_bank_line_v1',
    // the function asks for both by name; own money has neither
    {
      'p_line_id': lineId,
      'p_category_id': null,
      'p_vat_rate_id': null,
      'p_note': note,
      'p_request_id': requestId,
      'p_own_money': true,
    },
  );

  @override
  Future<BankOwnAccount> fetchOwnMoneyAccount(String lineId) async =>
      BankOwnAccount.fromJson(await _client.rpc<Object?>('own_money_account_v1', params: {'p_line_id': lineId}));

  @override
  Future<BankLineStatus?> unbookLine(
    String lineId, {
    required String reason,
    required String requestId,
    String? entryId,
  }) => _status('unbook_bank_line_v1', {
    'p_line_id': lineId,
    'p_reason': reason,
    'p_request_id': requestId,
    'p_entry_id': entryId,
  });

  @override
  Future<Map<String, BankLastTime>> fetchLastTime(String statementId) async {
    final rows = await _client.rpc<Object?>('bank_line_last_time_v1', params: {'p_statement_id': statementId});
    final known = [for (final row in rows is List ? rows : const <Object?>[]) ?BankLastTime.fromJson(row)];
    return {for (final last in known) last.lineId: last};
  }

  @override
  Future<BankLineStatus?> setAside(
    String lineId, {
    required BankSetAsideKind kind,
    required String note,
    required String requestId,
  }) => _status('set_aside_bank_line_v1', {
    'p_line_id': lineId,
    'p_kind': kind.wire,
    'p_note': note,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> reopen(
    String lineId, {
    required String reason,
    required String requestId,
  }) => _status('reopen_bank_line_v1', {
    'p_line_id': lineId,
    'p_reason': reason,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> pairLines(
    String lineId, {
    required String otherLineId,
    required String requestId,
  }) => _status('pair_bank_lines_v1', {
    'p_line_id': lineId,
    'p_other_line_id': otherLineId,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> returnLine(
    String lineId, {
    required String returnLineId,
    required String reason,
    required String requestId,
  }) => _status('return_bank_line_out_v1', {
    'p_line_id': lineId,
    'p_return_line_id': returnLineId,
    'p_reason': reason,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> attachDeclared(
    String lineId, {
    required String paymentLedgerId,
    required String requestId,
  }) => _status('attach_bank_line_payment_v1', {
    'p_line_id': lineId,
    'p_payment_ledger_id': paymentLedgerId,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> reconcileRefund(
    String lineId, {
    required String invoiceId,
    required String requestId,
    String? refundId,
  }) => refundId == null
      ? _status('reconcile_bank_line_refund_v1', {
          'p_line_id': lineId,
          'p_invoice_id': invoiceId,
          'p_request_id': requestId,
        })
      : _status('reconcile_bank_line_refund_part_v1', {
          'p_line_id': lineId,
          'p_invoice_id': invoiceId,
          'p_refund_id': refundId,
          'p_request_id': requestId,
        });

  @override
  Future<BankLineStatus?> matchSupplierCredit(
    String lineId, {
    required String creditId,
    required String requestId,
  }) => _status('match_bank_line_supplier_credit_v1', {
    'p_line_id': lineId,
    'p_credit_id': creditId,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> unmatchSupplierCredit(
    String lineId, {
    required String reason,
    required String requestId,
  }) => _status('unmatch_bank_line_supplier_credit_v1', {
    'p_line_id': lineId,
    'p_reason': reason,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> matchTillDeposit(String lineId, {required String sessionId, required String requestId}) =>
      _status('match_bank_line_till_deposit_v1', {
        'p_line_id': lineId,
        'p_session_id': sessionId,
        'p_request_id': requestId,
      });

  @override
  Future<BankLineStatus?> unmatchTillDeposit(String lineId, {required String reason, required String requestId}) =>
      _status('unmatch_bank_line_till_deposit_v1', {
        'p_line_id': lineId,
        'p_reason': reason,
        'p_request_id': requestId,
      });

  @override
  Future<BankLineStatus?> matchTillCards(
    String lineId, {
    required List<TillCardDay> days,
    required bool restOpen,
    required String requestId,
    int? feeCents,
  }) => _status('match_bank_line_till_cards_v1', {
    'p_line_id': lineId,
    'p_days': [for (final d in days) d.toJson()],
    'p_fee_cents': feeCents,
    'p_rest_open': restOpen,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> unmatchTillCards(String lineId, {required String reason, required String requestId}) =>
      _status('unmatch_bank_line_till_cards_v1', {'p_line_id': lineId, 'p_reason': reason, 'p_request_id': requestId});

  @override
  Future<BankLineStatus?> matchRecordedPayments(
    String lineId, {
    required List<String> paymentIds,
    required String requestId,
    int? feeCents,
    String? feeBillId,
  }) => _status('match_bank_line_recorded_v1', {
    'p_line_id': lineId,
    'p_payments': paymentIds,
    'p_fee_cents': feeCents,
    'p_fee_purchase_id': feeBillId,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> unmatchRecordedPayments(String lineId, {required String reason, required String requestId}) =>
      _status('unmatch_bank_line_recorded_v1', {'p_line_id': lineId, 'p_reason': reason, 'p_request_id': requestId});

  @override
  Future<PurchaseBankLines> fetchPurchaseLines(String workspaceId, String purchaseId) async =>
      PurchaseBankLines.fromJson(
        await _client.rpc<Object?>(
          'purchase_bank_lines_v1',
          params: {'p_workspace_id': workspaceId, 'p_purchase_id': purchaseId},
        ),
      );

  @override
  Future<BankLineStatus?> unreconcileRefund(
    String lineId, {
    required String reason,
    required String requestId,
  }) => _status('unreconcile_bank_line_refund_v1', {
    'p_line_id': lineId,
    'p_reason': reason,
    'p_request_id': requestId,
  });
}
