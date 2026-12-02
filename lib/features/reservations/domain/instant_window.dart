// SPDX-License-Identifier: AGPL-3.0-or-later

/// #4420 -- an instant read as a window: the plan at "now" and a room
/// tapped at an hour ask for the bookings that overlap one minute from it.
const Duration instantWindow = Duration(minutes: 1);
