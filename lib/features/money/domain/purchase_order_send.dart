// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — the e-mail attempts of a purchase order (`purchase_order_sends`,
// 0683), apart from the order itself (`purchase_order.dart`, which exports
// this file).
//
// Pure Dart: no Flutter, no l10n.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/failure/app_failure.dart' show TypedRefusal;

/// Where one e-mail attempt of an order stands. `unconfirmed` is nobody
/// knowing whether it left (a timeout): a person decides it, delivered or
/// not delivered; it is never sent again on its own.
enum PurchaseOrderSendState {
  pending('pending'),
  accepted('accepted'),
  refused('refused'),
  unconfirmed('unconfirmed'),
  delivered('delivered'),
  notDelivered('not_delivered');

  const PurchaseOrderSendState(this.wire);
  final String wire;

  static PurchaseOrderSendState of(String wire) =>
      values.firstWhere((s) => s.wire == wire, orElse: () => pending);
}

/// #3774 — an earlier e-mail of this order has no confirmed outcome (it is
/// unconfirmed, or pending past the bound): nothing was sent, and a person
/// decides the earlier one first.
class PurchaseOrderSendUndecided implements Exception {
  const PurchaseOrderSendUndecided();
}

/// The order changed on the server while its e-mail was asked for: nothing was
/// sent and nothing waits for a decision. The order is read again, and a
/// person sends it as it stands now.
class PurchaseOrderSendOvertaken implements TypedRefusal {
  const PurchaseOrderSendOvertaken();
}

/// One e-mail attempt of an order (`purchase_order_sends`, 0683).
class PurchaseOrderSend {
  const PurchaseOrderSend({
    required this.id,
    required this.orderId,
    required this.state,
    required this.recipient,
    this.providerId = '',
    this.reason = '',
    this.createdAt,
  });

  factory PurchaseOrderSend.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase order send');
    return PurchaseOrderSend(
      id: r.string('id'),
      orderId: r.string('order_id'),
      state: PurchaseOrderSendState.of(r.stringOr('state', 'pending')),
      recipient: r.stringOr('recipient'),
      providerId: r.stringOr('provider_id'),
      reason: r.stringOr('reason'),
      createdAt: DateTime.tryParse(
        r.stringOrNull('created_at') ?? r.stringOr('created_datetime'),
      ),
    );
  }

  final String id;
  final String orderId;
  final PurchaseOrderSendState state;
  final String recipient;
  final String providerId;
  final String reason;
  final DateTime? createdAt;

  /// Nobody knows whether it left: a person decides.
  bool get awaitsDecision => state == PurchaseOrderSendState.unconfirmed;
}
