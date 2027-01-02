// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Diagnostics page's third tab: how full the server is. How many businesses it holds of how many it takes, the size of the
// database, the people and the largest tables; no business is named. Its operator changes the number and opens or closes the
// server with the second factor; the server refuses anyone else. Below stand the other servers and the businesses at rest, which
// only the operator reads by name.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/adaptive/page_measure.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../workspace/domain/instance_capacity.dart';
import '../../../workspace/providers/instance_providers.dart';
import 'instance_businesses_at_rest.dart';
import 'instance_linked_servers.dart';
import 'instance_old_records.dart';
import 'instance_shown_businesses.dart';
import 'second_factor_sheet.dart';

/// The form's number of businesses, by its key.
const _limitField = 'limit';

/// The tab: the figures as they are read, or why there are none.
class InstanceBusinessesTab extends ConsumerWidget {
  const InstanceBusinessesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SingleChildScrollView(
    padding: AppSpacing.lgAll,
    child: FormColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AsyncReadBody<InstanceCapacity?>.part(
            value: ref.watch(instanceCapacityProvider),
            onRetry: () => ref.invalidate(instanceCapacityProvider),
            data: (capacity) => capacity == null
                ? Text(context.l10n.instanceCapacityUnknown, key: const ValueKey('instance-capacity-unknown'))
                : _Figures(capacity: capacity),
          ),
          const LinkedServersSection(),
          const BusinessesAtRestSection(),
          const ShownBusinessesSection(),
          const OldRecordsSection(),
        ],
      ),
    ),
  );
}

/// The figures of one server and the way to change its number.
class _Figures extends ConsumerWidget {
  const _Figures({required this.capacity});

  final InstanceCapacity capacity;

  /// Asks for the second factor when this session has none, then opens the form.
  Future<void> _change(BuildContext context, WidgetRef ref) async {
    if (!await SecondFactorSheet.ask(context, ref) || !context.mounted) return;
    await showTask<bool>(context, size: TaskSize.standard, builder: (_) => InstanceCapacityForm(capacity: capacity));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final count = l10n.instanceBusinessesOf(capacity.businesses, capacity.limit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(count, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        LinearProgressIndicator(
          key: const ValueKey('instance-capacity-bar'),
          value: capacity.share,
          semanticsLabel: count,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(switch (capacity) {
          InstanceCapacity(takesNew: false) => l10n.instanceBusinessesClosed,
          InstanceCapacity(isFull: true) => l10n.instanceBusinessesFull,
          _ => l10n.instanceBusinessesOpen,
        }),
        Text(l10n.instanceBusinessesPairs, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: AppSpacing.md),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            key: const ValueKey('instance-capacity-change'),
            onPressed: () => _change(context, ref),
            child: Text(l10n.instanceCapacityChange),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _Figure(name: l10n.instanceDatabaseSize, value: _size(context, capacity.databaseBytes)),
        _Figure(name: l10n.instancePeople, value: appFormatOf(context).number(capacity.people)),
        const SizedBox(height: AppSpacing.lg),
        SectionHeading(l10n.instanceLargestTables),
        for (final table in capacity.tables) _Figure(name: table.name, value: _size(context, table.bytes)),
      ],
    );
  }
}

/// One figure: what it is, and its value at the end of the line.
class _Figure extends StatelessWidget {
  const _Figure({required this.name, required this.value});

  final String name;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Row(
      spacing: AppSpacing.md,
      children: [
        Expanded(child: Text(name)),
        Text(value),
      ],
    ),
  );
}

/// [bytes] in the largest unit that leaves a number above one, as the reader writes numbers; one decimal below ten.
String _size(BuildContext context, int bytes) {
  const step = 1024;
  final l10n = context.l10n;
  var (value, unit) = (bytes / step, 0);
  while (value >= step && unit < 2) {
    value /= step;
    unit++;
  }
  final shown = appFormatOf(context).number(value, decimals: value < 10 && value != value.roundToDouble() ? 1 : 0);
  return switch (unit) {
    0 => l10n.instanceSizeKb(shown),
    1 => l10n.instanceSizeMb(shown),
    _ => l10n.instanceSizeGb(shown),
  };
}

/// The form of how many businesses the server takes and whether it takes new ones.
@visibleForTesting
class InstanceCapacityForm extends ConsumerStatefulWidget {
  const InstanceCapacityForm({required this.capacity, super.key});

  /// What the server says now, and the numbers it accepts.
  final InstanceCapacity capacity;

  @override
  ConsumerState<InstanceCapacityForm> createState() => _InstanceCapacityFormState();
}

class _InstanceCapacityFormState extends ConsumerState<InstanceCapacityForm> {
  late final _fields = FormControllers({_limitField: '${widget.capacity.limit}'});
  late bool _takesNew = widget.capacity.takesNew;

  /// The number typed, or null when the server does not accept it.
  int? get _limit => widget.capacity.limitTyped(_fields.text(_limitField));

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  /// Sends both values; what was typed stays when the server refuses or does not answer.
  Future<String?> _save() {
    final l10n = context.l10n;
    return guardSave(
      domain: 'instance',
      message: 'number of businesses not saved',
      action: () => ref.read(changeInstanceCapacityProvider)(limit: _limit!, takesNew: _takesNew),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.instanceCapacityNotSaved,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppFormSheet(
      title: l10n.instanceCapacityChange,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('instance-capacity-save'),
      validate: () => {
        if (_limit == null) _limitField: l10n.instanceCapacityLimitWrong(widget.capacity.limitMin, widget.capacity.limitMax),
      },
      onSubmit: _save,
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('instance-capacity-limit'),
          controller: _fields[_limitField],
          fieldKey: _limitField,
          label: l10n.instanceCapacityLimit,
          helper: l10n.instanceCapacityLimitHelper,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const FormGap(),
        AppSwitchRow(
          key: const ValueKey('instance-capacity-open'),
          title: l10n.instanceCapacityOpen,
          subtitle: l10n.instanceCapacityOpenHint,
          value: _takesNew,
          onChanged: (on) {
            _takesNew = on;
            refresh();
          },
        ),
      ],
    );
  }
}
