// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's sale and free grant of a pass in the Demo, as the server does them: a sale writes an invoice to the client
// and the pass waits for its payment; it is refused while the invoices to customers are switched off; a request sent
// again after a lost answer is answered once. The Demo keeps no freeze and
// no give-back: they are refused.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show minorToText;

import '../../../features/sessions/providers/session_providers.dart';
import '../../codes/dk_code.dart';
import '../data/demo_money.dart';
import '../data/demo_sessions.dart' show demoSessionRefusal;
import '../data/money/standalone/demo_standalone_domain.dart';
import '../demo_clock.dart' show demoDateOf;

/// Sells and grants the Demo's products, and keeps what each client was given.
class DemoDeskTasks implements DeskTasksPort {
  /// Over [_money]'s invoices; [products] reads a business's products, [invoicesOn] whether it writes invoices to
  /// customers.
  DemoDeskTasks(this._money, {required this.products, required this.invoicesOn});

  final DemoMoney _money;
  final Future<List<SessionProduct>> Function(String workspaceId) products;
  final bool Function() invoicesOn;

  /// What each client was given, by member id, and the requests answered.
  final Map<String, List<HeldEntitlement>> _given = {};
  final Set<String> _answered = {};

  /// What [memberId] was sold or granted since the Demo started.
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
    if (!invoicesOn()) throw demoSessionRefusal(DkCode.dki01, 'invoice_feature_disabled');
    final product = await _product(workspaceId, productId);
    await _invoice(workspaceId, requestId, holderId, product);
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
  }) async => throw demoSessionRefusal(DkCode.dko04, '{"reason": "demo"}');

  @override
  Future<DeskGiveBackDone> giveBack(
    String workspaceId, {
    required String requestId,
    required String useId,
    required String reason,
  }) async => throw demoSessionRefusal(DkCode.dko04, '{"reason": "use_unknown"}');

  /// The product [id] while it is on sale; refused as the server refuses one that is not.
  Future<SessionProduct> _product(String workspaceId, String id) async =>
      (await products(workspaceId)).where((p) => p.id == id && p.active).firstOrNull ??
      (throw demoSessionRefusal(DkCode.dko07, '{"reason": "product_unknown"}'));

  /// Keeps [product] as held by [holderId] from today, and the request as answered.
  void _give(String requestId, String holderId, SessionProduct product, HeldState state) {
    final today = demoDateOf(_money.clock());
    _answered.add(requestId);
    (_given[holderId] ??= []).add(
      HeldEntitlement(
        id: 'demo-given-$requestId',
        kind: product.kind,
        name: product.name,
        state: state,
        validFrom: today,
        validUntil: switch (product.validityDays) {
          final days? => DateTime(today.year, today.month, today.day + days),
          null => null,
        },
        sessions: product.sessions,
        sessionsLeft: product.sessions,
        quotaPeriod: product.quotaPeriod,
        quota: product.quota,
      ),
    );
  }

  /// Issues the invoice of [product] to [holderId], one line at its price, due today.
  Future<void> _invoice(String workspaceId, String requestId, String holderId, SessionProduct product) async {
    final commands = _money.standaloneInvoiceCommands;
    final today = demoDateOf(_money.clock());
    final saved = await commands.saveDraft(
      workspaceId: workspaceId,
      draft: StandaloneDraft(subjectMemberId: holderId, serviceDate: today, dueOn: today, lines: [
        StandaloneLine(
          description: product.name,
          quantity: '1',
          unitCode: lineUnitPiece,
          unitLabel: 'pc',
          unEceCode: 'H87',
          unitPrice: minorToText(product.priceMinor, product.currency),
          grossPrice: true,
          serviceId: product.catalogueItemId ?? '',
        ),
      ]),
    );
    await commands.issue(
      workspaceId: workspaceId,
      draftId: saved.draftId,
      revision: saved.revision,
      requestId: 'pass-$requestId',
    );
  }
}
