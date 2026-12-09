// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825 — the rules of a member's booking caps, apart from their dialogs: the
// presets offered, the custom count accepted, and what a pick means. Pure.

/// The open-reservation caps offered as chips (0044).
const reservationLimitPresets = [1, 2, 3, 5, 10];

/// The simultaneous-booking caps offered as chips (#628, 0119).
const simultaneousLimitPresets = [1, 2, 3, 5];

/// What the dialog answers for "no limit" or "the workspace's default".
const limitReset = -1;

/// A custom cap typed by the admin: a whole number from 1 to 100, else none.
int? customLimitOf(String text) {
  final value = int.tryParse(text.trim());
  return value == null || value < 1 || value > 100 ? null : value;
}

/// The cap a pick sets: [limitReset] clears it (null), any other is the count.
int? limitOfPick(int picked) => picked == limitReset ? null : picked;
