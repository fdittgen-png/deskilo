// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 5 -- the rental prices of the business's places: every level and its offices as a table, each with its
// prices per hour, half day and day; a place opens its prices as a task (a side panel at the desk, a sheet on a phone).
// The same rows are what a rental is charged by, and the Master data page counts them.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/failure/app_failure.dart';
import '../../core/format/cents.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/kit/page_back_button.dart';
import '../../core/ui/kit/page_title.dart';
import '../../core/ui/kit/records_table.dart';
import '../../features/money/domain/space_rental.dart';
import '../../features/money/presentation/rental/rental_words.dart';
import '../../features/money/providers/space_rental_providers.dart';
import '../../features/plan/providers/floor_plan_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';

/// A place that may be rented out: a level, or an office of it.
typedef RentablePlace = ({String id, String name, String levelName, bool isLevel});

/// Every level of the business and its offices, in the plan's order.
final _rentablePlacesProvider = FutureProvider.autoDispose<List<RentablePlace>>((ref) async {
  final levels = await ref.watch(levelsProvider.future);
  return [
    for (final level in levels) ...[
      (id: level.id, name: level.name, levelName: level.name, isLevel: true),
      for (final office in (await ref.watch(floorPlanProvider(level.id).future)).offices)
        (id: office.id, name: office.name, levelName: level.name, isLevel: false),
    ],
  ];
});

/// The words for one unit's price.
String _rentalUnitLabel(AppLocalizations l10n, RoomFeeUnit unit) => switch (unit) {
  RoomFeeUnit.hour => l10n.guestPassUnitHour,
  RoomFeeUnit.halfDay => l10n.spaceRentalPerHalfDay,
  RoomFeeUnit.day => l10n.guestPassUnitDay,
};

class SpaceRentalScreen extends ConsumerWidget {
  const SpaceRentalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final places = ref.watch(_rentablePlacesProvider);
    final fees = workspace == null ? null : ref.watch(spaceRentalFeesProvider(workspace.id));
    final money = appFormatOf(context).moneyIn(workspace?.currencyCode);
    String pricesOf(String placeId, List<SpaceRentalFee> all) => [
      for (final f in all)
        if (f.of(placeId)) '${_rentalUnitLabel(l10n, f.unit)} ${money.formatMinor(f.feeCents)}',
    ].join(' · ');
    return Scaffold(
      appBar: AppBar(leading: PageBackButton.fallback(context), title: PageTitle(l10n.spaceRentalFeesTitle)),
      body: Padding(
        padding: AppSpacing.gutterAll,
        child: AsyncReadBody<List<RentablePlace>>(
          value: places,
          onRetry: () => ref.invalidate(_rentablePlacesProvider),
          retryKey: const ValueKey('space-rental-retry'),
          data: (rows) => AsyncReadBody<List<SpaceRentalFee>>(
            value: fees ?? const AsyncValue.data([]),
            onRetry: () => workspace == null ? null : ref.invalidate(spaceRentalFeesProvider(workspace.id)),
            data: (all) => RecordsTable<RentablePlace>(
              tableId: 'space-rental',
              rows: rows,
              keyOf: (p) => p.id,
              searchText: (p) => '${p.name} ${p.levelName}',
              onOpen: (p) => _open(context, workspace?.id, workspace?.currencyCode, p, all),
              empty: Text(l10n.spaceRentalFeesNone),
              cardBuilder: (context, p) => ListTile(
                key: ValueKey('space-rental-${p.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(p.isLevel ? p.name : '${p.levelName} › ${p.name}'),
                subtitle: Text(pricesOf(p.id, all).isEmpty ? l10n.spaceRentalFeesNone : pricesOf(p.id, all)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, workspace?.id, workspace?.currencyCode, p, all),
              ),
              columns: [
                RecordColumn(
                  id: 'place',
                  label: l10n.spaceRentalFeesTitle,
                  flex: 4,
                  hideable: false,
                  cell: (_, p) => Text(
                    p.isLevel ? p.name : '${p.levelName} › ${p.name}',
                    key: ValueKey('space-rental-${p.id}'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                RecordColumn(
                  id: 'prices',
                  label: l10n.spaceRentalPricesHint,
                  flex: 6,
                  cell: (_, p) => Text(pricesOf(p.id, all), overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context, String? workspaceId, String? currency, RentablePlace place, List<SpaceRentalFee> all) {
    if (workspaceId == null || currency == null) return;
    unawaited(
      SpaceRentalFeesTask(
        workspaceId: workspaceId,
        currency: currency,
        place: place,
        fees: [for (final f in all) if (f.of(place.id)) f],
      ).open(context),
    );
  }
}

/// The prices of one place, set as a task: per hour, half day and day; an empty one is no price for that unit.
class SpaceRentalFeesTask extends ConsumerStatefulWidget {
  const SpaceRentalFeesTask({
    super.key,
    required this.workspaceId,
    required this.currency,
    required this.place,
    required this.fees,
  });

  final String workspaceId;

  /// The business's currency: the prices' own.
  final String currency;
  final RentablePlace place;
  final List<SpaceRentalFee> fees;

  Future<bool> open(BuildContext context) async =>
      await showTask<bool>(context, size: TaskSize.standard, builder: (_) => this) ?? false;

  @override
  ConsumerState<SpaceRentalFeesTask> createState() => _SpaceRentalFeesTaskState();
}

class _SpaceRentalFeesTaskState extends ConsumerState<SpaceRentalFeesTask> {
  late final _fields = FormControllers({
    for (final unit in RoomFeeUnit.values)
      unit.wire: switch (widget.fees.where((f) => f.unit == unit).firstOrNull) {
        final f? => centsToMajor(f.feeCents),
        null => '',
      },
  });

  String get _currency => widget.currency;

  int? _cents(RoomFeeUnit unit) =>
      appFormatOf(context).readAmount(_fields.text(unit.wire), currency: _currency, allowNegative: false).minor;

  Future<String?> _save() async {
    final l10n = context.l10n;
    final outcome = await ref.read(spaceRentalsProvider).setFees(
      widget.workspaceId,
      officeId: widget.place.isLevel ? null : widget.place.id,
      levelId: widget.place.isLevel ? widget.place.id : null,
      fees: [
        for (final unit in RoomFeeUnit.values)
          if (_cents(unit) case final cents? when cents > 0) (unit: unit, feeCents: cents),
      ],
    );
    switch (outcome) {
      case CommandDone():
        ref.invalidate(spaceRentalFeesProvider(widget.workspaceId));
        if (mounted) AppSnack.success(context, l10n.spaceRentalFeesSaved);
        return null;
      case CommandRefused(:final refusal):
        return rentalRefusalText(l10n, refusal);
      case CommandHeld() || CommandUnreached():
        return l10n.bookChartRefused;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppFormSheet(
      title: widget.place.isLevel ? widget.place.name : '${widget.place.levelName} › ${widget.place.name}',
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('space-rental-save'),
      onDispose: _fields.dispose,
      onSubmit: _save,
      builder: (context, refresh) => [
        Text(l10n.spaceRentalPricesHint),
        for (final unit in RoomFeeUnit.values) ...[
          const FormGap(),
          AppAmountField(
            key: ValueKey('space-rental-fee-${unit.wire}'),
            controller: _fields[unit.wire],
            fieldKey: unit.wire,
            label: _rentalUnitLabel(l10n, unit),
            currency: _currency,
            allowNegative: false,
          ),
        ],
      ],
    );
  }
}
