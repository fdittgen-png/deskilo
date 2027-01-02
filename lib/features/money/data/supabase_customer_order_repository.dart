// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- sales orders over the RPCs of 1115. A server refusal becomes
// a typed [OrderRefusal]; any other failure passes through untouched (a write
// is never retried here: the screen offers the retry).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/data/server_error.dart' show serverErrorCode;
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/customer_order.dart';
import 'order_refusals.dart';
import 'refusal_facts.dart';
import 'sales_list_reader.dart';
import 'supabase_standalone_invoice_commands.dart' show setDocumentPaymentTermsRpc;

/// The detail of the refusal to cancel an order whose linked buyer has its own complete or closed.
const _buyerDone = 'buyer_done';

/// What a refusal for the state of an order says, by its [details].
OrderRefusalKind _stateRefusal(String? details) => details == _buyerDone ? OrderRefusalKind.buyerDone : OrderRefusalKind.state;

class SupabaseCustomerOrderRepository implements CustomerOrderRepository {
  SupabaseCustomerOrderRepository(this._client);

  final SupabaseClient _client;

  /// The list, a page at a time.
  late final _pages = SalesListReader<CustomerOrder, CustomerOrderRow>(
    function: 'customer_orders_page_v1',
    askPage: (params) async => SalesListPage.fromJson(
      await _asRefusal(() => _client.rpc<Object?>('customer_orders_page_v1', params: params)),
      key: 'orders',
      row: CustomerOrderRow.fromJson,
    ),
    askWhole: (workspaceId) async => (await orders(workspaceId)).orders,
    pageOf: orderPageOf,
  );

  @override
  Future<SalesListPage<CustomerOrderRow>> ordersPage(
    String workspaceId,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit = salesListPageSize,
    SalesListKnown known = nothingKnown,
    bool fresh = true,
  }) =>
      _pages.page(workspaceId, query, after: after, limit: limit, known: known, fresh: fresh);

  /// Asks for the counts too, so the list and its chips are one answer of the server; the kind filters both. The late
  /// filter is sent only when asked, so the call stays the one an older server answers.
  @override
  Future<CustomerOrderList> orders(String workspaceId, {OrderStatus? status, OrderType? type, bool late = false}) async =>
      CustomerOrderList.fromJson(
        await _asRefusal(
          () => _client.rpc<Object?>(
            'customer_orders_v1',
            params: {
              'p_workspace_id': workspaceId,
              'p_status': status?.name,
              'p_counts': true,
              'p_type': type?.wire,
              if (late) 'p_late': true,
            },
          ),
        ),
      );

  @override
  Future<OrderHistoryPage> history(
    String workspaceId,
    String orderId, {
    int limit = orderHistoryPageSize,
    Map<String, Object?>? before,
  }) async => OrderHistoryPage.fromJson(
    await _asRefusal(
      () => _client.rpc<Object?>(
        'customer_order_history_v1',
        params: {'p_workspace_id': workspaceId, 'p_order_id': orderId, 'p_limit': limit, 'p_before': ?before},
      ),
    ),
  );

  @override
  Future<CustomerOrder> orderById(String workspaceId, String orderId) async => CustomerOrder.fromJson(
    await _asRefusal(
      () => _client.rpc<Object?>(
        'customer_order_v1',
        params: {'p_workspace_id': workspaceId, 'p_order_id': orderId},
      ),
    ),
  );

  @override
  Future<OrderSupply?> supply(String workspaceId, String orderId) async {
    try {
      return OrderSupply.read(
        await _asRefusal(
          () => _client.rpc<Object?>(
            'order_supply_v1',
            params: {'p_workspace_id': workspaceId, 'p_order_id': orderId},
          ),
        ),
      );
    } on Object catch (e, st) {
      if (serverErrorCode(e) != PgCode.pgrstFunctionNotFound) rethrow;
      // an older server: the order's page is as it was before the question existed
      TraceLogger.instance.log(TraceLevel.info, 'money', 'the server does not know order_supply_v1', error: e, stackTrace: st);
      return null;
    }
  }

  @override
  Future<List<OrderBacklogLine>> backlog(String workspaceId) async {
    final rows = await _asRefusal(
      () => _client.rpc<Object?>('order_backlog_v1', params: {'p_workspace_id': workspaceId}),
    );
    return rows is List ? [for (final row in rows) OrderBacklogLine.fromJson(row)] : const [];
  }

  @override
  Future<OrderSaved> saveDraft(
    String workspaceId, {
    required OrderDraftInput input,
    String? orderId,
    int? expectedVersion,
  }) async {
    final saved = OrderSaved.fromJson(
      await _asRefusal(
        () => _client.rpc<Object?>(
          'save_customer_order_draft_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_order_id': orderId,
          'p_expected_version': expectedVersion,
          ...input.toWire(),
          // only a new order is made by a request; one that is there is found by its id and its version
          if (orderId == null) 'p_request_id': ?input.requestId,
        },
      ),
      ),
    );
    // #4712 -- the terms the order names, on the draft just saved (1122)
    final terms = input.terms;
    if (terms != null) {
      await afterFirstWrite(
        () => _asRefusal(
          () => _client.rpc<Object?>(
            setDocumentPaymentTermsRpc,
            params: {
              'p_workspace_id': workspaceId,
              'p_document': 'order',
              'p_document_id': saved.orderId,
              'p_profile_id': terms.profileId,
            },
          ),
        ),
      );
    }
    return saved;
  }

  @override
  Future<OrderConfirmed> confirm(
    String workspaceId,
    String orderId, {
    required int revision,
    required int version,
  }) async => OrderConfirmed.fromJson(
    await _asRefusal(
      confirming: true,
      () => _client.rpc<Object?>(
        'confirm_customer_order_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_order_id': orderId,
          'p_revision': revision,
          'p_expected_version': version,
        },
      ),
    ),
  );

  @override
  Future<OrderSaved> amend(String workspaceId, String orderId) async => OrderSaved.fromJson(
    await _asRefusal(
      () => _client.rpc<Object?>(
        'amend_customer_order_v1',
        params: {'p_workspace_id': workspaceId, 'p_order_id': orderId},
      ),
    ),
  );

  @override
  Future<void> cancel(String workspaceId, String orderId, {required String reason}) async {
    await _asRefusal(
      () => _client.rpc<Object?>(
        'cancel_customer_order_v1',
        params: {'p_workspace_id': workspaceId, 'p_order_id': orderId, 'p_reason': reason},
      ),
    );
  }

  @override
  Future<OrderRestPreview> previewRest(String workspaceId, String orderId, {required int revision}) async {
    final answer = await _asRefusal(
      () => _client.rpc<Object?>(
        'customer_order_rest_preview_v1',
        params: {'p_workspace_id': workspaceId, 'p_order_id': orderId, 'p_revision': revision},
      ),
    );
    return OrderRestPreview.fromJson(JsonReader.of(answer, context: 'customer_order_rest_preview_v1'));
  }

  @override
  Future<void> closeRest(
    String workspaceId,
    String orderId, {
    required int revision,
    required String reason,
    required String requestId,
    int? totalMinor,
  }) async {
    await _asRefusal(
      () => _client.rpc<Object?>(
        'close_customer_order_rest_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_order_id': orderId,
          'p_revision': revision,
          'p_reason': reason,
          'p_request_id': requestId,
          'p_total_minor': ?totalMinor,
        },
      ),
    );
  }

  /// Sets the ship days through `set_order_ship_dates_v1` (1258); the answer is the ship days' new version.
  @override
  Future<int> setShipDates(
    String workspaceId,
    String orderId, {
    required int expectedVersion,
    required OrderShipDatesInput input,
  }) async {
    final answer = await _asRefusal(
      () => _client.rpc<Object?>(
        'set_order_ship_dates_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_order_id': orderId,
          'p_expected_version': expectedVersion,
          'p_header_date': input.orderDay == null ? null : isoDay(input.orderDay!),
          'p_lines': input.orderDay == null ? input.linesWire() : const <Object?>[],
        },
      ),
    );
    return JsonReader.of(answer, context: 'set_order_ship_dates_v1').integer('ship_dates_version');
  }

  /// Records a payment before the invoice through `record_order_payment_v1` (1284); the answer is the payment's event.
  @override
  Future<String> recordPayment(
    String workspaceId,
    String orderId, {
    required OrderPaymentInput input,
    required String requestId,
  }) async =>
      (await _asRefusal(
            () => _client.rpc<Object?>(
              'record_order_payment_v1',
              params: {
                'p_workspace_id': workspaceId,
                'p_order_id': orderId,
                'p_amount_cents': input.amountMinor,
                'p_method': input.method.wireName,
                'p_paid_on': isoDay(input.paidOn),
                'p_note': input.note,
                'p_request_id': requestId,
                // sent only when a deposit invoice was shown, so every other payment stays the call an older server answers
                'p_deposit_vat_minor': ?input.depositVatMinor,
              },
            ),
          ))!
          as String;

  @override
  Future<PaymentDeposit> paymentDeposit(
    String workspaceId,
    String orderId, {
    required int amountMinor,
    required DateTime paidOn,
  }) async =>
      PaymentDeposit.fromJson(JsonReader.of(await _asRefusal(
        () => _client.rpc<Object?>(
          'order_payment_deposit_v1',
          params: {
            'p_workspace_id': workspaceId,
            'p_order_id': orderId,
            'p_amount_minor': amountMinor,
            'p_paid_on': isoDay(paidOn),
          },
        ),
      ), context: 'order_payment_deposit_v1'));

  @override
  Future<PaymentDeposit> makeDeposit(String workspaceId, String orderId, {required String paymentId}) async =>
      PaymentDeposit.fromJson(JsonReader.of(await _asRefusal(
        () => _client.rpc<Object?>(
          'make_order_deposit_v1',
          params: {'p_workspace_id': workspaceId, 'p_order_id': orderId, 'p_payment_id': paymentId},
        ),
      ), context: 'make_order_deposit_v1'));

  @override
  Future<void> discardDraft(String workspaceId, String orderId) async {
    await _asRefusal(
      () => _client.rpc<Object?>(
        'discard_customer_order_draft_v1',
        params: {'p_workspace_id': workspaceId, 'p_order_id': orderId},
      ),
    );
  }

  @override
  Future<OrderFromQuote> fromQuote(String workspaceId, String quoteId) async => OrderFromQuote.fromJson(
    await _asRefusal(
      () => _client.rpc<Object?>(
        'create_order_from_quote_v1',
        params: {'p_workspace_id': workspaceId, 'p_quote_id': quoteId},
      ),
    ),
  );

  @override
  Future<QuoteConversionPrep> prepareInvoice(
    String workspaceId,
    String orderId, {
    required DateTime serviceDate,
    required DateTime dueOn,
  }) async => QuoteConversionPrep.fromJson(
    await _asRefusal(
      () => _client.rpc<Object?>(
        'prepare_order_invoice_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_order_id': orderId,
          'p_service_date': isoDay(serviceDate),
          'p_due_on': isoDay(dueOn),
        },
      ),
    ),
  );

  @override
  Future<QuoteConverted> invoice(
    String workspaceId,
    String orderId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async => QuoteConverted.fromJson(
    await _asRefusal(
      () => _client.rpc<Object?>(
        'invoice_customer_order_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_order_id': orderId,
          'p_draft_revision': draftRevision,
          'p_request_id': requestId,
          'p_reviewed_digest': reviewedDigest,
        },
      ),
    ),
  );

  /// The server's refusals of 1115 by code, the quotes' own: DKQ02 stale,
  /// DKQ01/DKQ03/DKQ05 the state, DKQ06 and DKI01 an incomplete order (the
  /// detail names the facts), DKQ10 switched off, DKN01 and DKQ07 not allowed;
  /// a return order's own: DKQ11 nothing moves on it, DKQ12 a line it may not
  /// take back; DKQ13 a configured price that moved since the save, with both prices; DKQ14 a discount above the
  /// business's maximum; DKQ15 goods to deliver without an address; DKQ16 a rest that is not closed; DKQ17 a delivery charge where the charges are stopped (the detail names the line and the level); DKC18 payments that would pass the order's total; DKU03 a customer met once without a name or a company, said as
  /// [oneTimePartyFact]. Anything else passes through untouched.
  /// While [confirming], DKQ16 says that a change goes below the deposits, not that a rest is kept.
  Future<T> _asRefusal<T>(Future<T> Function() body, {bool confirming = false}) async {
    try {
      return await body();
    } on Object catch (e, st) {
      final failure = appFailureFrom(e);
      TraceLogger.instance.log(TraceLevel.info, 'money', 'an order command or read: $failure', error: e, stackTrace: st);
      if (failure is! Refusal) rethrow;
      final facts = refusalFacts(failure.details);
      if (_depositRefusal(failure, facts, confirming: confirming) case final own?) Error.throwWithStackTrace(own, st);
      final kind = switch (failure.code) {
        DkCode.dkq02 => OrderRefusalKind.stale,
        DkCode.dkq08 => OrderRefusalKind.needsReview,
        DkCode.dkq01 || DkCode.dkq03 || DkCode.dkq05 => _stateRefusal(failure.details),
        DkCode.dkq06 || DkCode.dki01 || DkCode.dkq17 => OrderRefusalKind.incomplete,
        // the customer met once that the order makes needs a name or a company, as every customer does
        DkCode.dku03 => OrderRefusalKind.incomplete,
        DkCode.dkq10 => OrderRefusalKind.featureOff,
        DkCode.dkn01 || DkCode.dkq07 => OrderRefusalKind.notAllowed,
        DkCode.dkq11 => OrderRefusalKind.returnNotMoved,
        DkCode.dkq12 => OrderRefusalKind.returnExceeds,
        DkCode.dkq13 => OrderRefusalKind.pricesChanged,
        DkCode.dkq14 => OrderRefusalKind.discountTooHigh,
        DkCode.dkq15 => OrderRefusalKind.addressMissing,
        DkCode.dkq16 => OrderRefusalKind.restKept,
        DkCode.dkc18 => OrderRefusalKind.advanceTooHigh,
        _ => null,
      };
      if (kind == null) rethrow;
      final detail = failure.code == DkCode.dku03 ? oneTimePartyFact : facts?.stringOrNull('field') ?? failure.details ?? '';
      Error.throwWithStackTrace(OrderRefusal(kind, missing: detail.isEmpty ? const [] : detail.split(',')), st);
    }
  }

  /// What only the deposits of an order are refused for, with the figures the server named; null for any other refusal.
  static OrderRefusal? _depositRefusal(Refusal failure, JsonReader? facts, {required bool confirming}) {
    final words = (failure.details ?? '').split(',');
    return switch (failure.code) {
      DkCode.dkq23 => unpaidDepositRefusal(facts),
      DkCode.dkq03 when facts?.stringOrNull('reason') == 'collected' => OrderRefusal(
        OrderRefusalKind.collected,
        missing: [?facts?.stringOrNull('number')],
      ),
      DkCode.dkq02 when facts?.raw('vat_minor') != null => const OrderRefusal(OrderRefusalKind.depositVatChanged),
      DkCode.dkq16 when confirming && words.first == RestRefusalWords.advance => OrderRefusal(
        OrderRefusalKind.belowDeposits,
        missing: words.sublist(1),
      ),
      _ => null,
    };
  }
}
