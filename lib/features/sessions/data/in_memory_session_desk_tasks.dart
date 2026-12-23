// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's sale and free grant of a pass in memory, for the Demo and the tests, as the server does them: a sale writes
// an invoice to the client and the pass waits for its payment; it is refused while the invoices to customers are switched
// off; a request sent again after a lost answer is answered once. No freeze and no give-back is kept: they are refused.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/session_desk_customers.dart';
import '../domain/session_desk_tasks.dart';
import '../domain/session_holdings.dart';
import '../domain/session_products.dart';

/// Writes the invoice of a sale of a product to a client, in the store the memory's business keeps.
typedef PassInvoice = Future<void> Function(
  String workspaceId, {
  required String requestId,
  required String holderId,
  required SessionProduct product,
});

/// Sells and grants a business's products, and keeps what each client was given.
class InMemorySessionDeskTasks implements DeskTasksPort {
  /// [products] reads a business's products, [invoicesOn] whether it writes invoices to customers, and [invoice] writes
  /// the one of a sale; [today] is the business's day.
  InMemorySessionDeskTasks({
    required this.products,
    required this.invoicesOn,
    required this.invoice,
    required this.today,
  });

  final PassInvoice invoice;
  final DateTime Function() today;
  final Future<List<SessionProduct>> Function(String workspaceId) products;
  final bool Function() invoicesOn;

  /// What each client was given, by member id, and the requests answered.
  final Map<String, List<HeldEntitlement>> _given = {};
  final Set<String> _answered = {};

  /// What [memberId] was sold or granted since the memory started.
  List<HeldEntitlement> givenTo(String memberId) => _given[memberId] ?? const [];

  /// The same, as the desk's table says it.
  List<DeskHolding> holdingsOf(String memberId) => [
    for (final e in givenTo(memberId))
      DeskHolding(
        entitlementId: e.id,
        name: e.name,
        kind: e.kind,
        pending: e.state == HeldState.pending,
        sessionsLeft: e.sessionsLeft,
        validUntil: e.validUntil,
      ),
  ];

  @override
  Future<void> sell(
    String workspaceId, {
    required String requestId,
    required String holderId,
    required String productId,
  }) async {
    if (_answered.contains(requestId)) return;
    if (!invoicesOn()) throw _refused(DkCode.dki01, 'invoice_feature_disabled');
    final product = await _product(workspaceId, productId);
    await invoice(workspaceId, requestId: requestId, holderId: holderId, product: product);
    _give(requestId, holderId, product, HeldState.pending);
  }

  @override
  Future<void> grant(
    String workspaceId, {
    required String requestId,
    required String holderId,
    required String productId,
    required String reason,
  }) async {
    if (_answered.contains(requestId)) return;
    _give(requestId, holderId, await _product(workspaceId, productId), HeldState.active);
  }

  @override
  Future<void> freeze(
    String workspaceId, {
    required String requestId,
    required String entitlementId,
    required DateTime from,
    required DateTime to,
  }) async => throw _refused(DkCode.dko04, '{"reason": "demo"}');

  @override
  Future<DeskGiveBackDone> giveBack(
    String workspaceId, {
    required String requestId,
    required String useId,
    required String reason,
  }) async => throw _refused(DkCode.dko04, '{"reason": "use_unknown"}');

  /// The product [id] while it is on sale; refused as the server refuses one that is not.
  Future<SessionProduct> _product(String workspaceId, String id) async =>
      (await products(workspaceId)).where((p) => p.id == id && p.active).firstOrNull ??
      (throw _refused(DkCode.dko07, '{"reason": "product_unknown"}'));

  /// Keeps [product] as held by [holderId] from today, and the request as answered.
  void _give(String requestId, String holderId, SessionProduct product, HeldState state) {
    final from = today();
    _answered.add(requestId);
    (_given[holderId] ??= []).add(
      HeldEntitlement(
        id: 'demo-given-$requestId',
        kind: product.kind,
        name: product.name,
        state: state,
        validFrom: from,
        validUntil: switch (product.validityDays) {
          final days? => DateTime(from.year, from.month, from.day + days),
          null => null,
        },
        sessions: product.sessions,
        sessionsLeft: product.sessions,
        quotaPeriod: product.quotaPeriod,
        quota: product.quota,
      ),
    );
  }

  /// The server's refusal [code] with [details].
  static PostgrestException _refused(String code, String details) =>
      PostgrestException(message: 'session desk task refused', code: code, details: details);
}
