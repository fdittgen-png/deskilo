// SPDX-License-Identifier: AGPL-3.0-or-later

/// #4558 — the anchors of the space's availability and booking rules, kept
/// apart from [HelpAnchor] so neither file outgrows its length budget. They
/// join [HelpAnchor.all] through help_anchor_index.dart like every other.
abstract final class AvailabilityHelpAnchor {
  /// Which weekdays the space is open at all.
  static const availabilityOpenWeekdays =
      'user.workspace.availability.open-weekdays';

  /// Half day, full day, or a grid of N minutes.
  static const availabilityGranularity =
      'user.workspace.availability.granularity';

  /// The working day, which with the granularity defines a half-day.
  static const availabilityWorkingHours =
      'user.workspace.availability.working-hours';

  /// Dates the space is shut whatever the weekday.
  static const availabilityClosureDays =
      'user.workspace.availability.closure-days';

  /// The rules the server enforces on every creation path.
  static const availabilityPolicies = 'user.workspace.availability.policies';

  /// Whether a booking wholly in the past is allowed.
  static const availabilityAllowPast = 'user.workspace.availability.allow-past';

  /// Whether an administrator may end someone else's presence.
  static const availabilityAdminCheckout =
      'user.workspace.availability.admin-checkout';

  /// The four answers to a booking outside the opening hours.
  static const availabilityOutsideHours =
      'user.workspace.availability.outside-hours';

  /// Horizon, minimum and maximum duration, simultaneous bookings.
  static const availabilityLimits = 'user.workspace.availability.limits';
}
