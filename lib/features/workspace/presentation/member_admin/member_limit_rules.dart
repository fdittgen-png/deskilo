// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of a member's booking caps, apart from their dialog: the presets offered, the number a field accepts, and
// what the dialog answers. Pure.

/// The open-reservation caps offered as chips (0044).
const reservationLimitPresets = [1, 2, 3, 5, 10];

/// The simultaneous-booking caps offered as chips (#628, 0119).
const simultaneousLimitPresets = [1, 2, 3, 5];

/// The smallest and the largest open-reservation cap the server stores.
const reservationLimitRange = (min: 1, max: 100);

/// A cap typed by the admin: a whole number within [reservationLimitRange], else none.
int? customLimitOf(String text) {
  final value = int.tryParse(text.trim());
  return value == null || value < reservationLimitRange.min || value > reservationLimitRange.max ? null : value;
}

/// What the picker of a cap answers: left as it was, reset, or a number.
sealed class MemberLimitPick {
  const MemberLimitPick();
}

/// The dialog was closed without a choice.
final class LimitCancelled extends MemberLimitPick {
  const LimitCancelled();
}

/// The member has no cap of their own any more.
final class LimitReset extends MemberLimitPick {
  const LimitReset();
}

/// The member's cap is [value].
final class LimitNumber extends MemberLimitPick {
  const LimitNumber(this.value);

  final int value;
}
