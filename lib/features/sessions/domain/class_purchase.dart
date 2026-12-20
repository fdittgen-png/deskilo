// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Buying a place in a class: what the server offers for one class (class_buy_offer_v1), what a purchase answers
// (class_buy_v1, class_buy_cancel_v1), read where the row is read. The server decides every rule -- what pays, how
// long a place is held, what becomes of money after the hold -- and nothing here judges it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../money/domain/late_deposits.dart' show LateDepositState;
import 'session_booking.dart';

const _context = 'class_buy';

/// Where a bought place stands: [held] while its pass is paid, [paid] once booked, [lapsed] once let go (its hold
/// ended or the person released it). [unknown] answers a state this app does not know and allows no action.
enum ClassPurchaseState {
  held('held'),
  paid('paid'),
  lapsed('lapsed'),
  unknown('');

  const ClassPurchaseState(this.wire);

  final String wire;

  static ClassPurchaseState of(String? wire) =>
      values.where((s) => s != unknown && s.wire == wire).firstOrNull ?? unknown;
}

/// One pass on sale that pays for the class, as the purchase dialog offers it.
@immutable
final class ClassPassOption {
  const ClassPassOption({required this.id, required this.name, required this.priceMinor, required this.currency});

  final String id;
  final String name;

  /// The pass's price in minor units of [currency]: the purchase's total.
  final int priceMinor;
  final String currency;
}

/// One purchase of a place: the held place, the invoice to pay and its total, and money that arrived after its hold
/// ended with how the business settled it. Read by the purchase dialog to show a pending purchase again after a reload.
@immutable
final class ClassPurchase {
  const ClassPurchase({
    required this.id,
    required this.state,
    required this.holdUntil,
    required this.totalMinor,
    required this.currency,
    this.invoiceId,
    this.number = '',
    this.product = '',
    this.lateMinor = 0,
    this.lateState = LateDepositState.unknown,
  });

  final String id;
  final ClassPurchaseState state;

  /// Until when the place is held while it is paid.
  final DateTime holdUntil;
  final int totalMinor;
  final String currency;
  final String? invoiceId;

  /// The invoice's number, as the person finds it among their invoices.
  final String number;

  /// The pass bought, by its name.
  final String product;

  /// What arrived after the hold ended, and how the business settled it.
  final int lateMinor;
  final LateDepositState lateState;

  /// Whole minutes left of the hold at [now], rounded up so a hold with seconds left never reads as ended; 0 once
  /// it has ended.
  int minutesLeft(DateTime now) {
    final seconds = holdUntil.difference(now).inSeconds;
    return seconds <= 0 ? 0 : (seconds + Duration.secondsPerMinute - 1) ~/ Duration.secondsPerMinute;
  }
}

/// What a person may buy for one class: who sells it, the free cancellation, how long a bought place is held, whether
/// a pass they hold already pays for it, the passes on sale, their pending purchase and their late money.
@immutable
final class ClassBuyOffer {
  const ClassBuyOffer({
    required this.seller,
    required this.cancelHours,
    required this.holdMinutes,
    this.covered = false,
    this.products = const [],
    this.pending,
    this.late = const [],
  });

  final String seller;
  final int cancelHours;
  final int holdMinutes;

  /// Whether something the person holds pays for the class: it is booked without a purchase.
  final bool covered;
  final List<ClassPassOption> products;
  final ClassPurchase? pending;
  final List<ClassPurchase> late;
}

/// What a purchase answered: the class booked directly ([purchase] null, [booking] its state), or a place held with
/// its purchase.
@immutable
final class ClassBuyOutcome {
  const ClassBuyOutcome({required this.booking, this.purchase});

  final SessionBookingState booking;
  final ClassPurchase? purchase;
}

/// The offer [raw] (class_buy_offer_v1), typed.
ClassBuyOffer classBuyOfferFromJson(Object? raw) {
  final r = JsonReader.of(raw, context: '$_context.offer');
  final pending = r.objectOrNull('pending');
  return ClassBuyOffer(
    seller: r.stringOr('seller'),
    cancelHours: r.intOrNull('cancel_hours') ?? 0,
    holdMinutes: r.intOrNull('hold_minutes') ?? 0,
    covered: r.boolOr('covered', fallback: false),
    products: r.objects('products', _pass),
    pending: pending == null ? null : _purchase(pending),
    late: r.objects('late', _purchase),
  );
}

/// The answer [raw] of a purchase (class_buy_v1): a direct booking, or a held place with its purchase.
ClassBuyOutcome classBuyOutcomeFromJson(Object? raw) {
  final r = JsonReader.of(raw, context: '$_context.answer');
  // a purchase names itself; a direct booking answers only the booking's state
  if (r.stringOrNull('purchase_id') == null) {
    return ClassBuyOutcome(booking: SessionBookingState.of(r.stringOrNull('state')));
  }
  return ClassBuyOutcome(booking: SessionBookingState.held, purchase: _purchase(r));
}

/// The purchase [raw] as a release answers it (class_buy_cancel_v1).
ClassPurchase classPurchaseFromJson(Object? raw) => _purchase(JsonReader.of(raw, context: '$_context.purchase'));

ClassPassOption _pass(JsonReader p) => ClassPassOption(
  id: p.string('id'),
  name: p.stringOr('name'),
  priceMinor: p.intOrNull('price_minor') ?? 0,
  currency: p.stringOr('currency'),
);

ClassPurchase _purchase(JsonReader p) => ClassPurchase(
  id: p.string('purchase_id'),
  state: ClassPurchaseState.of(p.stringOrNull('state')),
  holdUntil: p.dateTime('hold_until'),
  totalMinor: p.intOrNull('total_minor') ?? 0,
  currency: p.stringOr('currency'),
  invoiceId: p.stringOrNull('invoice_id'),
  number: p.stringOr('number'),
  product: p.stringOr('product'),
  lateMinor: p.intOrNull('late_minor') ?? 0,
  lateState: LateDepositState.of(p.stringOrNull('reconcile_state')),
);
