// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';

/// Why goods are not sent again on their order.
enum GoodsAgainRefusal {
  /// The order is closed or cancelled: it takes no more goods.
  closed,

  /// The order names the pieces of the line, and only some of them came back.
  whole,

  /// They left on no delivery.
  noDelivery;

  /// What [error] says of it; null for a refusal about something else.
  static GoodsAgainRefusal? of(Object error) => switch (serverErrorCode(error)) {
    DkCode.dkq16 => closed,
    DkCode.dkj04 => whole,
    DkCode.dkg18 => noDelivery,
    _ => null,
  };
}
