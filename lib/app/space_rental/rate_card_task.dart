// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4720 -- one place's rate card, set as a task: its lines (a unit, a band of counts from..to, per unit or in all, a
// price), added and removed one by one, and for a table, an office or a seat whether it takes its parent's prices while
// it has none of its own. What the server refuses (bands that overlap, DKK42) is said before it is asked.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/failure/app_failure.dart';
import '../../core/format/cents.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/dropdown_field.dart';
import '../../core/ui/form_choice_controls.dart';
import '../../core/ui/form_kit.dart';
import '../../features/money/domain/space_rental.dart';
import '../../features/money/presentation/rental/rental_words.dart';
import '../../features/money/providers/space_rental_providers.dart';
import '../../l10n/app_localizations.dart';
import 'space_rental_screen.dart' show RentablePlace;

/// The units a place's line may be in: every unit but the catalogue's session.
final _lineUnits = [for (final u in PriceUnit.values) if (u != PriceUnit.session) u];

/// One line being edited.
class _LineDraft {
  _LineDraft({required this.unit, this.mode = PriceLineMode.perUnit, String from = '1', String to = '', String price = ''})
    : from = TextEditingController(text: from),
      to = TextEditingController(text: to),
      price = TextEditingController(text: price);

  PriceUnit unit;
  PriceLineMode mode;
  final TextEditingController from;
  final TextEditingController to;
  final TextEditingController price;

  void dispose() {
    from.dispose();
    to.dispose();
    price.dispose();
  }
}

class RateCardTask extends ConsumerStatefulWidget {
  const RateCardTask({
    super.key,
    required this.workspaceId,
    required this.currency,
    required this.place,
    required this.lines,
    required this.fallback,
  });

  final String workspaceId;

  /// The business's currency: the prices' own.
  final String currency;
  final RentablePlace place;
  final List<PriceRuleLine> lines;

  /// Whether the place takes its parent's prices while it has none.
  final bool fallback;

  Future<bool> open(BuildContext context) async =>
      await showTask<bool>(context, size: TaskSize.standard, builder: (_) => this) ?? false;

  @override
  ConsumerState<RateCardTask> createState() => _RateCardTaskState();
}

class _RateCardTaskState extends ConsumerState<RateCardTask> {
  late final _drafts = [
    for (final l in widget.lines)
      _LineDraft(
        unit: l.unit,
        mode: l.mode,
        from: '${l.fromUnits}',
        to: l.toUnits == null ? '' : '${l.toUnits}',
        price: centsToMajor(l.priceMinor),
      ),
  ];
  late bool _fallback = widget.fallback;

  void _dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
  }

  /// The lines as typed, or null when a count or a price cannot be read.
  List<PriceRuleLine>? _lines() {
    final format = appFormatOf(context);
    final out = <PriceRuleLine>[];
    for (final d in _drafts) {
      final from = int.tryParse(d.from.text.trim());
      final toText = d.to.text.trim();
      final to = toText.isEmpty ? null : int.tryParse(toText);
      final price = format.readAmount(d.price.text, currency: widget.currency, allowNegative: false).minor;
      if (from == null || (toText.isNotEmpty && to == null) || price == null) return null;
      out.add(
        PriceRuleLine(
          place: widget.place.place,
          unit: d.unit,
          fromUnits: from,
          toUnits: to,
          mode: d.mode,
          priceMinor: price,
        ),
      );
    }
    return out;
  }

  String? _problem(AppLocalizations l10n, List<PriceRuleLine>? lines) => switch (lines == null
      ? RateCardProblem.price
      : rateCardProblem(lines)) {
    RateCardProblem.band => l10n.spaceRentalBadBand,
    RateCardProblem.price => l10n.spaceRentalBadPrice,
    RateCardProblem.overlap => l10n.spaceRentalBandsOverlap,
    null => null,
  };

  Future<String?> _save() async {
    final l10n = context.l10n;
    final lines = _lines();
    if (_problem(l10n, lines) case final problem?) return problem;
    final outcome = await ref
        .read(spaceRentalsProvider)
        .setRateCard(widget.workspaceId, widget.place.place, lines!, fallback: _fallback);
    switch (outcome) {
      case CommandDone():
        ref
          ..invalidate(spaceRentalLinesProvider(widget.workspaceId))
          ..invalidate(spaceRentalFallbacksProvider(widget.workspaceId));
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
      title: widget.place.path,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('space-rental-save'),
      onDispose: _dispose,
      onSubmit: _save,
      builder: (context, refresh) => [
        Text(l10n.spaceRentalRateCardHint),
        if (widget.place.parent case final parent?) ...[
          const FormGap(),
          AppSwitchRow(
            key: const ValueKey('space-rental-fallback'),
            title: l10n.spaceRentalFallback(parent.name),
            value: _fallback,
            onChanged: (on) {
              _fallback = on;
              refresh();
            },
          ),
        ],
        for (final (i, d) in _drafts.indexed) ...[
          const FormGap(),
          _LineFields(
            index: i,
            draft: d,
            currency: widget.currency,
            onChanged: refresh,
            onRemove: () {
              _drafts.removeAt(i).dispose();
              refresh();
            },
          ),
        ],
        const FormGap(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('space-rental-add-line'),
            icon: const Icon(Icons.add),
            label: Text(l10n.spaceRentalAddLine),
            onPressed: () {
              _drafts.add(_LineDraft(unit: PriceUnit.day));
              refresh();
            },
          ),
        ),
      ],
    );
  }
}

/// The fields of one line: its unit and how it charges, then its band and its price.
class _LineFields extends StatelessWidget {
  const _LineFields({
    required this.index,
    required this.draft,
    required this.currency,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final _LineDraft draft;
  final String currency;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return Column(
      key: ValueKey('space-rental-line-$index'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: AppDropdownField<PriceUnit>(
                key: ValueKey('space-rental-line-$index-unit'),
                label: l10n.spaceRentalLineUnit,
                value: draft.unit,
                items: [for (final u in _lineUnits) (u, priceUnitLabel(l10n, u))],
                onChanged: (u) {
                  if (u != null) draft.unit = u;
                  onChanged();
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AppDropdownField<PriceLineMode>(
                key: ValueKey('space-rental-line-$index-mode'),
                label: l10n.spaceRentalLineMode,
                value: draft.mode,
                items: [
                  (PriceLineMode.perUnit, l10n.spaceRentalModeEach),
                  (PriceLineMode.flat, l10n.spaceRentalModeWhole),
                ],
                onChanged: (m) {
                  if (m != null) draft.mode = m;
                  onChanged();
                },
              ),
            ),
            IconButton(
              key: ValueKey('space-rental-line-$index-remove'),
              tooltip: l10n.spaceRentalRemoveLine,
              icon: const Icon(Icons.delete_outline),
              onPressed: onRemove,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: AppTextField(
                key: ValueKey('space-rental-line-$index-from'),
                controller: draft.from,
                label: l10n.spaceRentalLineFrom,
                keyboardType: TextInputType.number,
                inputFormatters: digits,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AppTextField(
                key: ValueKey('space-rental-line-$index-to'),
                controller: draft.to,
                label: l10n.spaceRentalLineTo,
                hint: l10n.spaceRentalLineToHint,
                keyboardType: TextInputType.number,
                inputFormatters: digits,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              flex: 2,
              child: AppAmountField(
                key: ValueKey('space-rental-line-$index-price'),
                controller: draft.price,
                label: l10n.spaceRentalLinePrice,
                currency: currency,
                allowNegative: false,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
