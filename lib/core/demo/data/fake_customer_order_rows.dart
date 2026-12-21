// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rows of the Demo's in-memory sales orders -- an order, its revisions and
// what kind it is -- as the Demo's order repository (fake_customer_orders.dart)
// keeps them. The kind follows the server's rules: it is sent as keys of the
// header and kept on the order, a return order names a confirmed or invoiced
// order of the same customer and a project order its project, and the kind is
// fixed from the first confirmation on. The Demo does not count what a return
// order takes back against what was delivered: the server does.
import 'package:meta/meta.dart';

import 'demo_orders_domain.dart';

/// One Demo order: its customer, number, state, kind and revisions.
class DemoOrderRow {
  DemoOrderRow(this.id, this.subjectId);

  final String id;
  final String subjectId;
  String? reference;
  OrderStatus status = OrderStatus.draft;
  String cancelReason = '';
  String? quoteId;
  String? quoteReference;
  ({String id, String? number})? invoice;
  final List<DemoOrderRevision> revisions = [];

  /// What kind of order it is; a sales order until a save names another.
  DemoOrderKind kind = const DemoOrderKind();

  /// #4880 -- the invoice draft prepared in the space's money, and the digest a changed total is reviewed against.
  String? draft;
  String digest = '';
}

/// One revision of a Demo order: the working draft or a confirmed one.
class DemoOrderRevision {
  DemoOrderRevision(this.revision, this.orderedOn, List<StandaloneLine> lines) : lines = [...lines];

  final int revision;
  DateTime orderedOn;
  DateTime? requestedOn;
  List<StandaloneLine> lines;
  String buyerReference = '';
  String notes = '';
  int version = 1;
  bool confirmed = false;
  bool superseded = false;
  int totalCents = 0;
  String? termsProfileId;

  /// The header fields, as the server's header store keeps them.
  Map<String, Object?> header = {};

  /// The invoice line snapshots of a confirmed revision.
  List<Map<String, Object?>> frozen = const [];

  /// The currency the revision is in: the one its header states, else the business's [business], as the server reads
  /// a revision that states none.
  String currencyOr(String business) => switch (header['currency']) {
    final String code => code,
    _ => business,
  };
}

/// What kind a Demo order is, with the order it returns or the project it is for.
@immutable
class DemoOrderKind {
  const DemoOrderKind({this.type = OrderType.sales, this.returnsOrderId, this.projectId});

  final OrderType type;
  final String? returnsOrderId;
  final String? projectId;

  /// The kind an order of this kind has after a save sending [header], as the
  /// server decides it: a header naming the kind gives it whole, one naming
  /// only the order returned or the project changes that one, none keeps it.
  /// Refused as the server refuses: a return order without its order or
  /// another kind with one, a project order without its project or another kind
  /// with one (incomplete); a change while [fixed], after the first
  /// confirmation (state). [returnable] says whether an order of the business
  /// may be returned by this order's customer.
  DemoOrderKind after(
    CustomerOrderHeader? header, {
    required bool fixed,
    required bool Function(String id) returnable,
  }) {
    final wire = header?.toWire() ?? const <String, Object?>{};
    final whole = wire.containsKey(OrderTypeKeys.type);
    final next = DemoOrderKind(
      type: whole ? header!.type : type,
      returnsOrderId: whole || wire.containsKey(OrderTypeKeys.returnsOrder) ? header!.returnsOrderId : returnsOrderId,
      projectId: whole || wire.containsKey(OrderTypeKeys.project) ? header!.projectId : projectId,
    );
    if ((next.type == OrderType.returnOrder) != (next.returnsOrderId != null)) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: [OrderTypeKeys.returnsOrder]);
    }
    if ((next.type == OrderType.project) != (next.projectId != null)) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: [OrderTypeKeys.project]);
    }
    if (next == this) return this;
    if (fixed) throw const OrderRefusal(OrderRefusalKind.state, missing: [OrderTypeKeys.type]);
    if (next.returnsOrderId case final id? when !returnable(id)) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: [OrderTypeKeys.returnsOrder]);
    }
    return next;
  }

  /// The kind's keys of the order's JSON, the returned order's number read by [referenceOf].
  Map<String, Object?> toJson(String? Function(String id) referenceOf) => {
    OrderTypeKeys.type: type.wire,
    OrderTypeKeys.returnsOrder: returnsOrderId,
    'returns_order_reference': switch (returnsOrderId) {
      final id? => referenceOf(id),
      null => null,
    },
    OrderTypeKeys.project: projectId,
  };

  @override
  bool operator ==(Object other) =>
      other is DemoOrderKind &&
      other.type == type &&
      other.returnsOrderId == returnsOrderId &&
      other.projectId == projectId;

  @override
  int get hashCode => Object.hash(type, returnsOrderId, projectId);
}
