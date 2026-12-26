// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One press for the usual case: the commands that make, confirm, deliver and invoice an order, called in turn. Each keeps
// its own document and number. The run can be asked again after any answer: it reads the order first and goes on from what
// already stands, so nothing is made twice.
import '../../../core/backend/sent_requests.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/ids/request_id.dart';
import '../domain/all_at_once.dart' show wantedLater;
import '../domain/customer_order.dart';
import '../domain/delivery_facts.dart';
import '../domain/goods_delivery.dart';
import '../domain/previewed_document.dart';
import 'customer_order_commands.dart';

/// A part of the run, in the order they are made.
enum AtOnceStep { order, confirm, deliver, invoice }

/// What a run answered; [orderId] is the order it stands at, null while none was made.
sealed class AtOnceAnswer {
  const AtOnceAnswer(this.orderId);
  final String? orderId;
}

/// Everything stands; [invoice] is the invoice the order became.
final class AtOnceDone extends AtOnceAnswer {
  const AtOnceDone(super.orderId, this.invoice);
  final QuoteConverted invoice;
}

/// The run stopped before [missing]; what comes before it stands.
base class AtOnceStopped extends AtOnceAnswer {
  const AtOnceStopped(super.orderId, this.missing, {this.outcome, this.facts = const [], this.changed = false, this.later = false, this.rest = false});

  final AtOnceStep missing;

  /// What the server answered to that step; null when the order could not be read, or there is nothing to say of it.
  final CommandOutcome<Object?>? outcome;

  /// The facts the invoice still lacks, by the server's words.
  final List<String> facts;

  /// Whether somebody moved the order meanwhile, so that it can no longer go on.
  final bool changed;

  /// Whether goods are wanted on a later day, which only the order says: they are not delivered today.
  final bool later;

  /// Whether a delivery entered by hand left goods out, which the run does not deliver unasked.
  final bool rest;
}

/// The run stopped before the delivery of [order]: a line left is kept piece by piece, or the customer wants a code of its own
/// on each unit ([unitCodes]), and a person names them in the delivery sheet. Nothing was sent.
final class AtOnceNamesPieces extends AtOnceStopped {
  AtOnceNamesPieces(this.order, {this.unitCodes = false}) : super(order.id, AtOnceStep.deliver);
  final CustomerOrder order;
  final bool unitCodes;
}

/// The order and the delivery stand, and the invoice would not be the one that was said: it is checked by a person first.
final class AtOnceDiffers extends AtOnceAnswer {
  const AtOnceDiffers(super.orderId, this.order, this.prep);
  final CustomerOrder order;
  final QuoteConversionPrep prep;
}

/// One run over a quote ([quoteId]) or an order ([orderId]). Kept for every retry: the delivery and the invoice have one
/// request identity each, made with the run.
class DeliverAndInvoice {
  DeliverAndInvoice({
    required this.workspaceId,
    required this.orders,
    required this.deliveries,
    required this.today,
    required this.dueOn,
    required this.saidTotalCents,
    this.quoteId,
    String? orderId,
  }) : assert(quoteId != null || orderId != null, 'a run starts from a quote or an order'),
       _orderId = orderId,
       _next = orderId == null ? AtOnceStep.order : AtOnceStep.deliver;

  final String workspaceId;
  final CustomerOrderCommands orders;
  final GoodsDeliveryPort deliveries;

  /// The day the goods leave and the invoice is dated.
  final DateTime Function() today;

  /// The day the invoice falls due, asked when it is prepared.
  final DateTime Function() dueOn;

  /// The total the person agreed to: another one is never invoiced unseen.
  final int saidTotalCents;
  final String? quoteId;

  final _deliveryRequest = newRequestId();
  final _invoiceRequest = newRequestId();
  String? _orderId;
  AtOnceStep _next;
  Future<AtOnceAnswer>? _running;

  /// The order the run works on, once it is known.
  String? get orderId => _orderId;

  /// The first step that is still missing, as far as the run knows.
  AtOnceStep get next => _next;

  /// Makes what is missing. Asked again while it works, it answers the same run. After a delivery entered by hand it is
  /// asked not to deliver ([delivers] false): what that delivery left out stays until the next press.
  Future<AtOnceAnswer> go({bool delivers = true}) =>
      _running ??= _go(delivers: delivers).whenComplete(() => _running = null);

  /// The run's steps, from the first one that does not stand yet.
  Future<AtOnceAnswer> _go({required bool delivers}) async {
    if (_orderId == null) {
      // asked again, the server answers the order the quote already has
      switch (await orders.fromQuote(workspaceId, quoteId!)) {
        case CommandDone(:final value):
          _orderId = value.orderId;
          _next = AtOnceStep.confirm;
        case final other:
          return _stopped(other);
      }
    }
    var order = await orders.read(workspaceId, _orderId!);
    if (order == null) return _stopped(null);
    if (order.status == OrderStatus.draft) {
      _next = AtOnceStep.confirm;
      final draft = order.draft;
      if (draft == null) return _stopped(null);
      final day = today();
      if (draft.lines.any((l) => l.suppliesGoods && wantedLater(l.requestedOn ?? draft.requestedOn, day))) {
        return AtOnceStopped(_orderId, _next, later: true);
      }
      final confirmed = await orders.confirm(workspaceId, order.id, revision: draft.revision, version: draft.draftVersion);
      if (confirmed is! CommandDone<OrderConfirmed>) return _stopped(confirmed);
      _next = AtOnceStep.deliver;
      order = await orders.read(workspaceId, order.id);
      if (order == null) return _stopped(null);
    }
    if (order.invoice case final made?) return _done(QuoteConverted(invoiceId: made.id, number: made.number, replayed: true));
    if (order.status != OrderStatus.confirmed) return AtOnceStopped(_orderId, _next, changed: true);
    return await _deliver(order, delivers: delivers) ?? await _invoice(order);
  }

  /// Delivers what is left of [order]; null when nothing is left any more. It stops where a person names pieces first, where
  /// that cannot be read, and, unless it [delivers], where anything is left.
  Future<AtOnceAnswer?> _deliver(CustomerOrder order, {required bool delivers}) async {
    _next = AtOnceStep.deliver;
    final delivery = order.delivery;
    // what the server does not say of the goods is not taken for delivered
    if (delivery == null || delivery.state == OrderDeliveryState.unknown) return _stopped(null);
    final left = {for (final line in delivery.lines) if (!line.left.isZero) line.lineId: line.left};
    if (left.isNotEmpty) {
      if (!delivers) return AtOnceStopped(_orderId, _next, rest: true);
      final read = await runCommand(
        () => deliveries.facts(workspaceId, GoodsDeliverySource.order, order.id),
        what: 'how the goods of an order are tracked was not read',
      );
      if (read is! CommandDone<DeliveryFacts>) return _stopped(read);
      if (read.value.needsPieces(left.keys)) return AtOnceNamesPieces(order);
      if (read.value.needsUnitCodes(left.keys)) return AtOnceNamesPieces(order, unitCodes: true);
      final made = await runCommand(
        () => sentRequests.send(
          _deliveryRequest,
          () => deliveries.deliver(
            workspaceId,
            GoodsDeliverySource.order,
            order.id,
            lines: left,
            requestId: _deliveryRequest,
          ),
        ),
        what: 'the goods of an order were not delivered',
      );
      if (made is! CommandDone<DeliveryMade>) return _stopped(made);
    }
    _next = AtOnceStep.invoice;
    return null;
  }

  /// Prepares the invoice of [order] and issues it when it is the one that was said. Its service date is the last day the
  /// goods left, which a delivery entered by hand may have said as an earlier one.
  Future<AtOnceAnswer> _invoice(CustomerOrder order) async {
    final made = await runCommand(
      () => deliveries.deliveries(workspaceId, GoodsDeliverySource.order, order.id),
      what: 'the deliveries of an order were not read',
    );
    if (made is! CommandDone<List<GoodsDelivery>>) return _stopped(made);
    final day = lastDeliveryDay(made.value) ?? today();
    final prepared = await orders.prepareInvoice(workspaceId, order.id, serviceDate: day, dueOn: dueOn());
    if (prepared is! CommandDone<QuoteConversionPrep>) return _stopped(prepared);
    final prep = prepared.value;
    if (!prep.issuable) {
      final facts = prep.documentOfLines(order.current?.frozen ?? const []).missing;
      return AtOnceStopped(_orderId, _next, facts: facts);
    }
    if (prep.contextChanged || prep.wouldBeTotalCents != saidTotalCents) {
      // read again: what was delivered a moment ago is no longer to be delivered
      return AtOnceDiffers(_orderId, await orders.read(workspaceId, order.id) ?? order, prep);
    }
    return switch (await orders.invoice(
      workspaceId,
      order.id,
      draftRevision: prep.draftRevision,
      requestId: _invoiceRequest,
    )) {
      CommandDone(:final value) => _done(value),
      final other => _stopped(other),
    };
  }

  AtOnceDone _done(QuoteConverted invoice) => AtOnceDone(_orderId, invoice);

  /// The run at the step that did not go through, with what the server answered to it.
  AtOnceStopped _stopped(CommandOutcome<Object?>? outcome) => AtOnceStopped(_orderId, _next, outcome: outcome);
}
