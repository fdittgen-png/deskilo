// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import '../../../core/settings/setting_defaults.g.dart';
import '../../../core/settings/settings.dart';
import '../../../core/time/calendar_days.dart';
import 'invoice_due.dart';

/// Mahnwesen (#472): the parameterizable dunning policy of a workspace,
/// stored in `workspaces.dunning_rules` (migration 0093) — and the pure
/// suggestion rule derived from it. A human sends reminders unless the
/// owner explicitly turned [automatic] on (#726); since #1913 automation
/// is never a default. Whether a reminder may actually be sent is the
/// server's `invoice_dunning_state` — frozen maturity, collectible
/// remainder and holds — which the sweep and the manual action share.
class DunningRules {
  const DunningRules({
    this.levels = 3,
    this.firstAfterDays = SettingDefaults.dunningFirstAfterDays,
    this.betweenDays = 14,
    this.automatic = false,
  });

  /// [settings] is the workspace's settings snapshot (#2484): the first
  /// reminder's delay is a SETTING (`dunning.first_after_days`), so with a
  /// snapshot it comes from there. The rules keep a mirror of it for the
  /// configuration transfer (the server keeps the two in step); without a
  /// snapshot the mirror, then the registry's own default, answer.
  factory DunningRules.fromJson(Map<String, dynamic> json, {SettingsSet? settings}) {
    final r = JsonReader(json, context: 'dunning_rules');
    int read(String key, int fallback, {int min = 1, int max = 365}) =>
        (r.intOrNull(key) ?? fallback).clamp(min, max);

    return DunningRules(
      levels: read(keyLevels, 3, max: 9),
      firstAfterDays: (settings?.read<int>(settingFirstAfterDays) ??
              r.intOrNull(keyFirstAfterDays) ??
              SettingDefaults.dunningFirstAfterDays)
          .clamp(1, 365),
      betweenDays: read(keyBetweenDays, 14),
      // #1913: automation is an explicit owner choice; a missing key
      // means off, never on.
      automatic: r.boolOr(keyAutomatic, fallback: false),
    );
  }

  /// These rules with the first reminder's delay taken from [settings]
  /// (null: unchanged, the registry's own default stands).
  DunningRules withSettings(SettingsSet? settings) => settings == null
      ? this
      : copyWith(firstAfterDays: settings.read<int>(settingFirstAfterDays).clamp(1, 365));

  /// Maximum number of reminder levels (level 1 = the friendly
  /// Zahlungserinnerung; higher levels read firmer).
  final int levels;

  /// Days from issue to the due day, where the invoice froze none; level 1 is
  /// due the day after.
  final int firstAfterDays;

  /// Days after the previous reminder before the next level is
  /// suggested.
  final int betweenDays;

  /// #726 — the daily sweep applies the levels by itself; off, the
  /// rules stay a policy the owner applies one tap at a time.
  final bool automatic;

  static const String keyLevels = 'levels';
  static const String keyFirstAfterDays = 'first_after_days';

  /// The registry key of the first reminder's delay (#2484).
  static const String settingFirstAfterDays = 'dunning.first_after_days';
  static const String keyBetweenDays = 'between_days';
  static const String keyAutomatic = 'automatic';

  static const DunningRules defaults = DunningRules();

  Map<String, Object> toJson() => {
        keyLevels: levels,
        keyFirstAfterDays: firstAfterDays,
        keyBetweenDays: betweenDays,
        keyAutomatic: automatic,
      };

  DunningRules copyWith({
    int? levels,
    int? firstAfterDays,
    int? betweenDays,
    bool? automatic,
  }) =>
      DunningRules(
        levels: levels ?? this.levels,
        firstAfterDays: firstAfterDays ?? this.firstAfterDays,
        betweenDays: betweenDays ?? this.betweenDays,
        automatic: automatic ?? this.automatic,
      );

  @override
  bool operator ==(Object other) =>
      other is DunningRules &&
      other.levels == levels &&
      other.firstAfterDays == firstAfterDays &&
      other.betweenDays == betweenDays &&
      other.automatic == automatic;

  @override
  int get hashCode =>
      Object.hash(levels, firstAfterDays, betweenDays, automatic);
}

/// The reminder level DUE for an open invoice under [rules], or null
/// when none is: all levels sent, or the waiting period still runs.
/// None is due before the invoice is late (`invoice_due.dart`): level 1
/// starts the day after its frozen [dueOn] (#1913), or after the term of
/// [DunningRules.firstAfterDays] where none was recorded; every further
/// level waits [DunningRules.betweenDays]
/// calendar days after the PREVIOUS reminder, whatever the hour it was sent
/// at, as the server's `invoice_dunning_state` counts them. [at] carries the
/// business's calendar day (#3659) and [lastReminderOn] is the business's day
/// of the last reminder: neither is ever the device's.
int? dueReminderLevel({
  required DateTime issuedAt,
  required int reminderCount,
  required DateTime? lastReminderOn,
  required DunningRules rules,
  required BusinessMoment at,
  DateTime? dueOn,
}) {
  final today = at.today;
  if (reminderCount >= rules.levels) return null;
  // A reminder sent by hand before the term does not open the next level early.
  if (!invoiceDue(
    dueOn: dueOn,
    issuedAt: issuedAt,
    termDays: rules.firstAfterDays,
    now: today,
  ).overdue) {
    return null;
  }
  if (reminderCount == 0) return 1;
  final since = lastReminderOn ?? issuedAt;
  if (calendarDaysBetween(since, today) < rules.betweenDays) return null;
  return reminderCount + 1;
}
