// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';

/// Why goods are not sent again on their order.
enum GoodsAgainRefusal {
  /// The order is closed or cancelled: it takes no more goods.
  closed,

  /// The buyer accepted them, or some of them.
  accepted,

  /// The order names the pieces of the line, and only some of them came back.
  whole,

  /// They left on no delivery.
  noDelivery;

  /// What [error] says of it; null for a refusal about something else.
  static GoodsAgainRefusal? of(Object error) => switch (serverErrorCode(error)) {
    DkCode.dkq16 => mostOf(error) == null ? closed : accepted,
    DkCode.dkj04 => whole,
    DkCode.dkg18 => noDelivery,
    _ => null,
  };

  static final _number = RegExp(r'^[0-9]+(\.[0-9]+)?$');

  /// How much of the goods may still be sent again, where [error] refuses them because the buyer accepted the others.
  static ExactQuantity? mostOf(Object error) => switch (serverErrorDetails(error)?.split(',')) {
    ['accepted', final most] when _number.hasMatch(most) => ExactQuantity.parse(most),
    _ => null,
  };
}
