// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day and the times of the rent-out form: the day beside its times where the room holds both, one under the other on a
// phone; and the end as a time of that day or as a length ("1 month").
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/picked_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/domain/price_units.dart';
import '../../../money/presentation/rental/rental_words.dart';
import '../../domain/rent_out_time.dart';

/// The fields of the time, by the key each shows its problem under.
abstract final class RentOutTimeKeys {
  static const day = 'day';
  static const until = 'until';
  static const count = 'count';

  /// The words of [problem], under the field it is about.
  static FieldErrors errorsOf(AppLocalizations l10n, RentOutTimeProblem? problem) => switch (problem) {
    null => const {},
    RentOutTimeProblem.noDay => {day: l10n.dateFieldRequired},
    RentOutTimeProblem.pastDay => {day: l10n.spaceRentalPastDay},
    RentOutTimeProblem.endNotAfterStart => {until: l10n.spaceRentalEndNotAfterStart},
    RentOutTimeProblem.length => {count: l10n.spaceRentalLengthInvalid},
  };
}

/// The units a length is chosen in.
final _lengthUnits = [
  for (final u in PriceUnit.values)
    if (u.hasLength) u,
];

/// The day, From, and Until or the length of [time], which it changes and then says so through [onChanged].
class RentOutTimeFields extends StatelessWidget {
  const RentOutTimeFields({
    required this.time,
    required this.count,
    required this.today,
    required this.onChanged,
    super.key,
  });

  final RentOutTime time;

  /// The text of "How many", kept by the form.
  final TextEditingController count;

  /// The business's day, the first that can be chosen; null when its calendar is not known.
  final DateTime? today;
  final VoidCallback onChanged;

  /// The field of one time of the day, picked on the clock.
  Widget _clock(BuildContext context, String key, String label, int minute, ValueChanged<int> onPicked, {String? fieldKey}) {
    final shown = businessClockFormatOf(context)
        .wallTime(DateTime(2000, 1, 1, minute ~/ Duration.minutesPerHour, minute % Duration.minutesPerHour));
    Future<void> pick() async {
      final picked = await showAppTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: minute ~/ Duration.minutesPerHour, minute: minute % Duration.minutesPerHour),
        helpText: label,
      );
      if (picked == null) return;
      onPicked(picked.hour * Duration.minutesPerHour + picked.minute);
      onChanged();
    }

    return PickedField(
      controlKey: key,
      label: label,
      text: shown,
      icon: Icons.schedule_outlined,
      fieldKey: fieldKey,
      onPick: () => unawaited(pick()),
    );
  }

  Widget _day(AppLocalizations l10n) => AppDateField(
    key: const ValueKey('space-rent-out-day'),
    fieldKey: RentOutTimeKeys.day,
    label: l10n.appointmentDay,
    value: time.day,
    first: today,
    isRequired: true,
    onChanged: (read) {
      // a day the field refuses is no day; only today bounds it, so one out of its range has passed
      time
        ..day = read.date
        ..dayPassed = read.problem == DateInputProblem.outOfRange;
      onChanged();
    },
  );

  /// Whether the rental ends at a time of its day, or the unit its length is counted in.
  Widget _length(AppLocalizations l10n) => AppDropdownField<PriceUnit?>(
    key: const ValueKey('space-rent-out-unit'),
    label: l10n.spaceRentalLength,
    value: time.unit,
    items: [
      (null, l10n.spaceRentalLengthUntil),
      for (final u in _lengthUnits) (u, priceUnitLabel(l10n, u)),
    ],
    onChanged: (u) {
      time.unit = u;
      onChanged();
    },
  );

  Widget _count(AppLocalizations l10n) => AppTextField(
    key: const ValueKey('space-rent-out-count'),
    controller: count,
    fieldKey: RentOutTimeKeys.count,
    label: l10n.spaceRentalLengthCount,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    onChanged: (text) {
      time.units = int.tryParse(text.trim());
      onChanged();
    },
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final from = _clock(context, 'space-rent-out-from', l10n.planFromLabel, time.startMinute, (m) => time.startMinute = m);
    final until = _clock(context, 'space-rent-out-until', l10n.planUntilLabel, time.endMinute, (m) => time.endMinute = m,
        fieldKey: RentOutTimeKeys.until);
    final byLength = time.unit != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldPair(
          first: _day(l10n),
          second: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              from,
              if (!byLength) ...[const FormGap(), until],
            ],
          ),
        ),
        const FormGap(),
        if (byLength) FieldPair(first: _length(l10n), second: _count(l10n)) else _length(l10n),
      ],
    );
  }
}
