// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/core/time/picker_windows.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../providers/expense_schedule_providers.dart';
import '../../providers/supplier_providers.dart';
import 'new_supplier.dart';

/// The supplier a new schedule pays: the workspace's ACTIVE suppliers, or
/// none. Nothing is shown while the suppliers are switched off or when no
/// active supplier can be offered (a member who may not read the
/// suppliers reads none).
class ScheduleSupplierField extends ConsumerWidget {
  const ScheduleSupplierField({
    required this.workspaceId,
    required this.value,
    required this.onChanged,
    this.forBusiness = false,
    super.key,
  });

  /// Whether the business pays: the supplier is then needed, so a new one can be entered from here, and the suppliers
  /// are offered whichever function opens their own page.
  final bool forBusiness;

  final String workspaceId;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offered = ref.watch(scheduleSuppliersProvider(workspaceId));
    // read again with every change of the suppliers: the choice stays meanwhile, unless the app is filmed
    final shown = ref.watch(keepsShownPeopleProvider) ? offered : offered.settledRead;
    final keep = ref.watch(keepsShownPeopleProvider);
    final all = ref.watch(suppliersProvider(workspaceId)).shownRead(keep: keep);
    // a contract needs its supplier: a read that failed is said, or the one already there would be entered again
    if (forBusiness && all.hasError && !all.hasValue) {
      return ReadFailureBanner(error: all.error!, onRetry: () => ref.invalidate(suppliersProvider(workspaceId)));
    }
    final active = forBusiness
        ? [for (final s in all.value ?? const <Supplier>[]) if (s.isActive) s] // empty-ok: loading, a failure is said above
        : shown.value ?? const <Supplier>[]; // empty-ok: without suppliers the field is left out
    final l10n = context.l10n;
    final add = forBusiness
        ? TextButton.icon(
            key: const ValueKey('schedule-supplier-new'),
            icon: const Icon(Icons.add),
            label: Text(l10n.projectsNewSupplier),
            onPressed: () async {
              final id = await NewSupplierFlow(ref, workspaceId: workspaceId).add(context);
              if (id != null) onChanged(id);
            },
          )
        : null;
    if (active.isEmpty) return add ?? const SizedBox.shrink();
    final choice = Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: AppDropdownField<String?>(
        key: const ValueKey('schedule-supplier'),
        value: active.any((s) => s.id == value) ? value : null,
        label: l10n.scheduleSupplierLabel,
        items: [
          (null, l10n.scheduleNoSupplier),
          for (final s in active) (s.id, '${s.number} · ${s.name}'),
        ],
        onChanged: onChanged,
      ),
    );
    return add == null ? choice : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [choice, add]);
  }
}

/// The name of the supplier [supplierId] among [workspaceId]'s suppliers,
/// archived ones included: a schedule keeps reading who it pays.
String? scheduleSupplierName(
  WidgetRef ref,
  String workspaceId,
  String? supplierId,
) {
  if (supplierId == null) return null;
  for (final s
      in ref.watch(suppliersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
          const <Supplier>[]) {
    if (s.id == supplierId) return s.name;
  }
  return null;
}

/// The last date of a schedule; left empty where that is allowed, it runs until
/// stopped. [onChanged] receives what the typed or picked text reads as.
class ScheduleEndsTile extends StatelessWidget {
  const ScheduleEndsTile({
    required this.startsOn,
    required this.endsOn,
    required this.onChanged,
    this.showProblem = false,
    this.isRequired = false,
    super.key,
  });

  /// Whether a last day was chosen as the end, so that it cannot stay empty.
  final bool isRequired;

  final DateTime startsOn;
  final DateTime? endsOn;
  final ValueChanged<DateRead> onChanged;
  final bool showProblem;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppDateField(
      key: const ValueKey('schedule-ends'),
      label: l10n.scheduleEndsOn,
      helper: isRequired ? null : l10n.scheduleNoEnd,
      isRequired: isRequired,
      value: endsOn,
      first: startsOn,
      last: startsOn.add(PickerWindows.tenYears),
      showProblem: showProblem,
      onChanged: onChanged,
    );
  }
}

/// The first date of a new schedule: from a year back to two years ahead.
class ScheduleStartsField extends StatelessWidget {
  const ScheduleStartsField({
    required this.now,
    required this.value,
    required this.showProblem,
    required this.onChanged,
    super.key,
  });

  final DateTime now;
  final DateTime? value;
  final bool showProblem;
  final ValueChanged<DateRead> onChanged;

  @override
  Widget build(BuildContext context) => AppDateField(
    label: context.l10n.scheduleStartsOn,
    value: value,
    first: now.subtract(PickerWindows.pastYear),
    last: now.add(PickerWindows.nextTwoYears),
    isRequired: true,
    showProblem: showProblem,
    // recorder-key-exempt: the sheet keys this field (`schedule-starts`).
    onChanged: onChanged,
  );
}

/// Closes the new-schedule sheet with its entries, unless a date or the
/// amount could not be read: then [onUnread], and the sheet stays open with
/// each field saying why under itself.
void submitScheduleEntries(
  BuildContext context, {
  required DateRead starts,
  required DateRead ends,
  required String amount,
  required String currency,
  required VoidCallback onUnread,
}) {
  final unread =
      starts.date == null ||
      ends.problem != null ||
      appFormatOf(context)
              .readAmount(amount, currency: currency, allowNegative: false)
              .problem !=
          null;
  unread ? onUnread() : Navigator.of(context).pop(true);
}
