// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4689 -- the fee bands of the pricing page as a table: the range each band covers, its monthly fee and its overage,
// one band corrected in a task beside the table (a side panel at the desk). The bands always tile 0 to 100 %: a band's
// lower bound is the previous band's upper one, and the last ends at 100 %. What a task changes is a draft until the
// page's one Save (#3072).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/records_in_section.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../domain/fee_band.dart';

/// One band as edited: its upper bound and its two prices. The lower bound is the previous band's upper one, so the
/// bands tile (0, 100] once every `toPct` holds.
class BillingBandDraft {
  BillingBandDraft({required this.toPct, required this.feeCents, required this.overageCents});

  /// The draft a stored [band] starts as.
  BillingBandDraft.of(FeeBand band) : this(toPct: band.toPct, feeCents: band.feeCents, overageCents: band.overageFeeCents);

  /// A new draft with the same prices that ends at [toPct].
  BillingBandDraft endingAt(int? toPct) =>
      BillingBandDraft(toPct: toPct, feeCents: feeCents, overageCents: overageCents);

  int? toPct;
  int? feeCents;
  int? overageCents;

  /// #4651 -- the fields whose value does not hold, said on the band's row until it is corrected.
  final Set<BillingBandField> problems = {};
}

/// A field of a band.
enum BillingBandField { to, fee, overage }

/// A band of the table: where it is, from where it starts and where it ends.
typedef BandRow = ({int index, BillingBandDraft draft, int from, int to});

/// The bands as a table; a row opens its correction ([onOpen]), and the row's menu removes it ([onRemove]).
class BillingBandsTable extends StatelessWidget {
  const BillingBandsTable({
    super.key,
    required this.bands,
    required this.currencyCode,
    required this.vatShare,
    required this.overage,
    required this.onOpen,
    required this.onRemove,
  });

  final List<BillingBandDraft> bands;
  final String currencyCode;

  /// "incl. VAT x" for a gross amount, or null (#537).
  final String? Function(int? cents) vatShare;

  /// Whether places are booked: only then is there a use beyond the share, and a price for it.
  final bool overage;
  final ValueChanged<int> onOpen;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(currencyCode);
    String amount(int? cents) {
      final share = vatShare(cents);
      final written = cents == null ? '—' : money.formatMinor(cents);
      return share == null ? written : '$written · $share';
    }

    final rows = <BandRow>[
      for (var i = 0; i < bands.length; i++)
        (
          index: i,
          draft: bands[i],
          from: i == 0 ? 0 : bands[i - 1].toPct ?? 0,
          to: i == bands.length - 1 ? 100 : bands[i].toPct ?? 0,
        ),
    ];
    final format = appFormatOf(context);
    String range(BandRow b) => l10n.billingBandRange(format.ratePercent(b.from), format.ratePercent(b.to));
    return RecordsInSection(
      rows: rows.length,
      table: RecordsTable<BandRow>(
        tableId: 'billing-bands',
        rows: rows,
        keyOf: (b) => '${b.index}',
        nameOf: range,
        searchText: range,
        onOpen: (b) => onOpen(b.index),
        empty: const SizedBox.shrink(),
        initialQuery: const RecordsQuery(sortColumn: 'range'),
        rowActions: (b) => [
          if (b.index < bands.length - 1) // #194 the last band ends at 100 % and stays
            RecordAction(
              id: 'remove',
              label: l10n.billingRemoveBand,
              icon: Icons.delete_outline,
              destructive: true,
              onRun: (b) => onRemove(b.index),
            ),
        ],
        cardBuilder: (context, b) => ListTile(
          key: ValueKey('billing-band-${b.index}'),
          contentPadding: EdgeInsets.zero,
          leading: b.draft.problems.isEmpty ? null : const Icon(Icons.error_outline),
          title: Text(range(b)),
          subtitle: Text(overage ? l10n.billingBandSummary(amount(b.draft.feeCents), amount(b.draft.overageCents)) : amount(b.draft.feeCents)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => onOpen(b.index),
        ),
        columns: [
          RecordColumn(
            id: 'range',
            label: l10n.billingBandUsage,
            flex: 3,
            hideable: false,
            sortKey: (b) => b.index,
            cell: (context, b) => Row(
              key: ValueKey('billing-band-${b.index}'),
              children: [
                if (b.draft.problems.isNotEmpty) ...[
                  Icon(Icons.error_outline, size: 18, color: Theme.of(context).colorScheme.error),
                  const SizedBox(width: AppSpacing.xs),
                ],
                Flexible(child: Text(range(b), overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
          RecordColumn(
            id: 'fee',
            label: l10n.billingBandFee,
            flex: 4,
            numeric: true,
            cell: (_, b) => Text(amount(b.draft.feeCents), overflow: TextOverflow.ellipsis),
          ),
          if (overage) RecordColumn(
            id: 'overage',
            label: l10n.billingBandOverage,
            flex: 4,
            numeric: true,
            cell: (_, b) => Text(amount(b.draft.overageCents), overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}

/// One band corrected beside the table: its upper bound (the last band ends at 100 %), its fee and, where places are
/// booked, its overage. The
/// bound stays between the band's lower bound and the next band's upper one, so the bands keep tiling.
class BillingBandTask extends StatefulWidget {
  const BillingBandTask({
    super.key,
    required this.draft,
    required this.from,
    required this.upTo,
    required this.isLast,
    required this.currencyCode,
    required this.overage,
    required this.onDone,
    this.onRemove,
  });

  final BillingBandDraft draft;
  final int from;

  /// The highest the bound may go: the next band's upper bound, less one.
  final int upTo;
  final bool isLast;
  final String currencyCode;

  /// Whether the price of what is used beyond the share is asked; the stored one stays when it is not.
  final bool overage;

  /// Given the band as corrected.
  final ValueChanged<BillingBandDraft> onDone;

  /// Removes the band (its range merges into the previous one); null for the only band. On a phone, where a card has
  /// no menu, this is the way to remove one.
  final VoidCallback? onRemove;

  Future<void> open(BuildContext context) async =>
      showTask<bool>(context, size: TaskSize.standard, builder: (_) => this);

  @override
  State<BillingBandTask> createState() => _BillingBandTaskState();
}

class _BillingBandTaskState extends State<BillingBandTask> {
  late final _to = TextEditingController(text: '${widget.draft.toPct ?? ''}');
  late final _fee = TextEditingController(text: _written(widget.draft.feeCents));
  late final _overage = widget.overage ? TextEditingController(text: _written(widget.draft.overageCents)) : null;

  String _written(int? cents) =>
      cents == null ? '' : amountInputText(cents, currency: widget.currencyCode, locale: appFormatOf(context).locale);

  @override
  void dispose() {
    _to.dispose();
    _fee.dispose();
    _overage?.dispose();
    super.dispose();
  }

  Map<String, String> _problems() {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final to = int.tryParse(_to.text.trim());
    return {
      if (!widget.isLast && (to == null || to <= widget.from || to > widget.upTo))
        'to': l10n.billingBandToRange('${widget.from + 1}', '${widget.upTo}'),
      if (format.parseMinor(_fee.text) == null) 'fee': l10n.fieldProblemNotANumber,
      if (_overage case final overage? when format.parseMinor(overage.text) == null) 'overage': l10n.fieldProblemNotANumber,
    };
  }

  Future<String?> _done() async {
    final format = appFormatOf(context);
    widget.onDone(
      BillingBandDraft(
        toPct: widget.isLast ? widget.draft.toPct : int.parse(_to.text.trim()),
        feeCents: format.parseMinor(_fee.text),
        overageCents: switch (_overage) {
          final overage? => format.parseMinor(overage.text),
          null => widget.draft.overageCents,
        },
      ),
    );
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppFormSheet(
      title: l10n.billingBandTitle(
        l10n.billingBandRange(
          appFormatOf(context).ratePercent(widget.from),
          appFormatOf(context).ratePercent(widget.isLast ? 100 : widget.draft.toPct ?? 100),
        ),
      ),
      submitLabel: l10n.billingBandApply,
      submitKey: const ValueKey('billing-band-apply'),
      validate: _problems,
      onSubmit: _done,
      builder: (context, refresh) => [
        Text(l10n.billingBandApplyNote, style: Theme.of(context).textTheme.bodySmall),
        const FormGap(),
        if (!widget.isLast) ...[
          AppTextField(
            key: const ValueKey('billing-band-to'),
            controller: _to,
            fieldKey: 'to',
            label: l10n.billingBandTo,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const FormGap(),
        ],
        AppAmountField(
          key: const ValueKey('billing-band-fee'),
          controller: _fee,
          fieldKey: 'fee',
          label: l10n.billingBandFee,
          currency: widget.currencyCode,
          allowNegative: false,
        ),
        if (_overage case final overage?) ...[
          const FormGap(),
          AppAmountField(
            key: const ValueKey('billing-band-overage'),
            controller: overage,
            fieldKey: 'overage',
            label: l10n.billingBandOverage,
            currency: widget.currencyCode,
            allowNegative: false,
          ),
        ],
        if (widget.onRemove case final remove?) ...[
          const FormGap(),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('billing-band-remove'),
              icon: const Icon(Icons.delete_outline),
              label: Text(l10n.billingRemoveBand),
              onPressed: () {
                remove();
                Navigator.of(context).pop(true);
              },
            ),
          ),
        ],
      ],
    );
  }
}
