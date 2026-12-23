// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4720 -- one place's rate card, set as a task: its lines (a unit, a band of counts from..to, per unit or in all, a
// price), added and removed one by one, and for a table, an office or a seat whether it takes its parent's prices while
// it has none of its own. A room of the studio has one card for everyone and one for each practitioner given a price of
// their own; every card opened is saved. What the server refuses (bands that overlap, DKK42) is said before it is asked.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend/write_may_be_saved.dart';
import '../../core/data/app_failure_from.dart';
import '../../core/failure/app_failure.dart';
import '../../core/format/cents.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/trace/server_answer_text.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/dropdown_field.dart';
import '../../core/ui/form_choice_controls.dart';
import '../../core/ui/form_kit.dart';
import '../../features/money/domain/space_rental.dart';
import '../../features/money/presentation/rental/rental_words.dart';
import '../../features/money/providers/space_rental_providers.dart';
import '../../l10n/app_localizations.dart';
import 'rentable_places.dart';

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

/// The task that edits the card of [p], from [all] the business's lines and the places in [fallbacks] that take their
/// parent's prices; [people] are who may have a price of their own for a studio room.
RateCardTask rateCardOf(
  RentablePlace p,
  List<PriceRuleLine> all,
  Set<String> fallbacks,
  List<({String id, String name})> people, {
  required String workspaceId,
  required String currency,
}) => RateCardTask(
  workspaceId: workspaceId,
  currency: currency,
  place: p,
  lines: [
    for (final l in all)
      if (l.place.id == p.place.id) l,
  ],
  fallback: fallbacks.contains(p.place.id),
  practitioners: p.place.kind == RentalPlaceKind.sessionRoom ? people : const [],
);

/// The rate card of one place, or of a studio room for everyone and for each of [practitioners].
class RateCardTask extends ConsumerStatefulWidget {
  const RateCardTask({
    super.key,
    required this.workspaceId,
    required this.currency,
    required this.place,
    required this.lines,
    required this.fallback,
    this.practitioners = const [],
  });

  final String workspaceId;

  /// The business's currency: the prices' own.
  final String currency;
  final RentablePlace place;
  final List<PriceRuleLine> lines;

  /// Whether the place takes its parent's prices while it has none.
  final bool fallback;

  /// Who may have a price of their own; none for a place, which costs everyone the same.
  final List<({String id, String name})> practitioners;

  Future<bool> open(BuildContext context) async =>
      await showTask<bool>(context, size: TaskSize.standard, builder: (_) => this) ?? false;

  @override
  ConsumerState<RateCardTask> createState() => _RateCardTaskState();
}

class _RateCardTaskState extends ConsumerState<RateCardTask> {
  /// The cards opened so far, by the practitioner each is for (null: everyone), as they are typed.
  late final _cards = <String?, List<_LineDraft>>{null: _saved(null)};

  /// Whose card is shown.
  String? _shown;

  List<_LineDraft> get _drafts => _cards[_shown]!;

  /// The lines kept for [practitionerId], ready to edit.
  List<_LineDraft> _saved(String? practitionerId) => [
    for (final l in widget.lines)
      if (l.practitionerId == practitionerId)
        _LineDraft(
          unit: l.unit,
          mode: l.mode,
          from: '${l.fromUnits}',
          to: l.toUnits == null ? '' : '${l.toUnits}',
          price: centsToMajor(l.priceMinor),
        ),
  ];
  late bool _fallback = widget.fallback;

  /// Whether a card was saved from this form, or may have been: a later one the server stopped then no longer says
  /// that nothing was saved.
  bool _mayBeSaved = false;

  void _dispose() {
    for (final d in _cards.values.expand((drafts) => drafts)) {
      d.dispose();
    }
  }

  /// The lines of [drafts] as typed, or null when a count or a price cannot be read.
  List<PriceRuleLine>? _lines(List<_LineDraft> drafts) {
    final format = appFormatOf(context);
    final out = <PriceRuleLine>[];
    for (final d in drafts) {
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

  /// Saves every card opened; the first that is wrong or refused is shown and its reason said. Saving again repeats the
  /// ones that went through, which changes nothing.
  Future<String?> _save() async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final cards = {for (final MapEntry(key: who, value: drafts) in _cards.entries) who: _lines(drafts)};
    for (final MapEntry(key: who, value: lines) in cards.entries) {
      if (_problem(l10n, lines) case final problem?) {
        _shown = who;
        return problem;
      }
    }
    for (final MapEntry(key: who, value: lines) in cards.entries) {
      final outcome = await ref
          .read(spaceRentalsProvider)
          .setRateCard(widget.workspaceId, widget.place.place, lines!, fallback: _fallback, practitionerId: who);
      if (outcome is CommandDone) {
        _mayBeSaved = true;
        continue;
      }
      _shown = who;
      return switch (outcome) {
        CommandRefused(:final refusal) => rentalRefusalText(l10n, refusal, place: widget.place.name, format: format),
        CommandUnreached(:final failure) => _unreachedText(l10n, failure),
        CommandHeld() || CommandDone() => l10n.bookChartRefused,
      };
    }
    ref
      ..invalidate(spaceRentalLinesProvider(widget.workspaceId))
      ..invalidate(spaceRentalFallbacksProvider(widget.workspaceId));
    if (mounted) AppSnack.success(context, l10n.spaceRentalFeesSaved);
    return null;
  }

  /// What a card that got no answer, for [failure], says; from then on it may be saved, unless the server undid it.
  String _unreachedText(AppLocalizations l10n, AppFailure failure) {
    final said = afterUnknown(failure, earlier: _mayBeSaved);
    _mayBeSaved = _mayBeSaved || writeMayBeSaved(said);
    return serverAnswerText(l10n, said) ?? l10n.bookChartRefused;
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
        if (widget.practitioners.isNotEmpty) ...[
          const FormGap(),
          AppDropdownField<String?>(
            key: const ValueKey('space-rental-for'),
            label: l10n.rateCardFor,
            value: _shown,
            items: [
              (null, l10n.rateCardForEveryone),
              for (final p in widget.practitioners) (p.id, p.name),
            ],
            onChanged: (who) {
              _cards.putIfAbsent(who, () => _saved(who));
              _shown = who;
              refresh();
            },
          ),
        ],
        if (widget.place.parent case final parent? when widget.place.place.kind.hasParent) ...[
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
            // another practitioner's card is another set of fields
            key: ValueKey((_shown, d)),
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
    super.key,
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
                label: l10n.standaloneInvoiceLineUnit,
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
                label: l10n.servicesPrice,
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
