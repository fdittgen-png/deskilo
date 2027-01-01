// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who pays a recurring expense: the person, who is paid back, or the business, whose supplier's bills are matched.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/business_contract.dart';

/// The choice of who pays, with what it means where the business does.
class SchedulePayerChoice extends StatelessWidget {
  const SchedulePayerChoice({required this.value, required this.onChanged, super.key});

  final SchedulePayer value;
  final ValueChanged<SchedulePayer> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        AppDropdownField<SchedulePayer>(
          key: const ValueKey('schedule-payer'),
          value: value,
          label: l10n.schedulePayerLabel,
          items: [
            (SchedulePayer.person, l10n.schedulePayerPerson),
            (SchedulePayer.business, l10n.schedulePayerBusiness),
          ],
          onChanged: (v) => onChanged(v ?? value),
        ),
        if (value == SchedulePayer.business) ...[
          const FormGap.small(),
          Text(
            l10n.scheduleBusinessHint,
            key: const ValueKey('schedule-business-hint'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
