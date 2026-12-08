// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the owner-facing processes the setup levels are kept for.

/// The owner-facing processes, in the guide's order.
enum SetupProcess {
  bookings,
  community,
  money,
  payments,
  tax,
  purchases,
  presentation,
  operations,
  assistant,
}
