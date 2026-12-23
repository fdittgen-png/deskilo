// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet that proposes a member's own prices: it opens on the tap and fills in when the deal of today, the levels, the
// services and the packages are read; what is sent goes through validation like every deal.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/read_task.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/choice_menu.dart';
import '../../../../l10n/app_localizations.dart';
import '../../providers/credit_providers.dart';
import '../../providers/money_providers.dart';

/// What the sheet proposes; a null field keeps the tariff.
typedef _Deal = ({
  int? feeCents,
  int? overageCents,
  double? discountPercent,
  int? subscriptionPct,
  String note,
  Map<String, Map<String, int>> items,
});

/// What a row of the table prices, with the word its keys carry.
enum _Part {
  fee('fee'),
  service('services'),
  package('packages'),
  overage('overage'),
  discount('discount');

  const _Part(this.word);

  /// For a service and a package also the kind the deal files its price under.
  final String word;
}

/// What tells one row from another: its part, and the id of the service or package (empty for the others).
typedef _RowId = ({_Part part, String id});

const _RowId _fee = (part: _Part.fee, id: '');
const _RowId _overage = (part: _Part.overage, id: '');
const _RowId _discount = (part: _Part.discount, id: '');

/// The end of the widget keys of the row [id].
String _keyOf(_RowId id) => id.id.isEmpty ? id.part.word : 'item-${id.part.word}-${id.id}';

/// Whether [deal] keeps the tariff in everything.
bool _proposesNothing(_Deal deal) =>
    deal.feeCents == null &&
    deal.overageCents == null &&
    deal.subscriptionPct == null &&
    deal.discountPercent == null &&
    deal.items.isEmpty;

/// The proposal sheet an owner or finance admin uses for a member
/// (#739): a table of what differs from the tariff, each row with the price
/// of now and the new one; the deal goes through validation. [waitingDeal] draws the request that still
/// waits for a decision, from the feature that owns requests; it calls back
/// once the request is over, and the sheet closes.
Future<void> showPriceNegotiationSheet(
  BuildContext context,
  WidgetRef ref, {
  required ({String id, String name}) member,
  required MoneyFormat currency,
  required Widget Function(VoidCallback onDone) waitingDeal,
  bool readOnly = false,
}) async {
  final l10n = context.l10n;
  final deal = await showReadTask<_Deal>(
    context,
    size: TaskSize.standard,
    title: '${l10n.negotiationProposeTitle} · ${member.name}',
    reads: [priceNegotiationProvider(member.id), subscriptionLevelsProvider, servicesProvider, packagesProvider],
    builder: (_, ref) => _PriceForm(ref: ref, memberId: member.id, currency: currency, readOnly: readOnly, waitingDeal: waitingDeal),
  );
  if (deal == null || readOnly || !context.mounted) return;
  if (!await runGuarded(
    context,
    domain: 'money',
    message: 'propose price negotiation failed',
    errorText: l10n.negotiationNotProposed,
    action: () => ref.read(commercialTermsProvider).proposePriceNegotiation(
          memberId: member.id,
          feeCents: deal.feeCents,
          overageFeeCents: deal.overageCents,
          discountPercent: deal.discountPercent,
          note: deal.note,
          subscriptionPct: deal.subscriptionPct,
          items: deal.items,
        ),
  )) {
    return;
  }
  ref.invalidate(priceNegotiationProvider(member.id));
  if (!context.mounted) return;
  AppSnack.success(context, l10n.negotiationProposed);
}

/// The fields of the proposal, filled once from what the sheet has read ([ref]); it pops the [_Deal] to send.
class _PriceForm extends StatefulWidget {
  const _PriceForm({required this.ref, required this.memberId, required this.currency, required this.readOnly, required this.waitingDeal});

  final WidgetRef ref;
  final String memberId;
  final MoneyFormat currency;
  final bool readOnly;
  final Widget Function(VoidCallback onDone) waitingDeal;

  @override
  State<_PriceForm> createState() => _PriceFormState();
}

class _PriceFormState extends State<_PriceForm> {
  late final _current = widget.ref.read(priceNegotiationProvider(widget.memberId)).requireValue;
  late final _services = widget.ref.read(servicesProvider).requireValue;
  late final _packages = widget.ref.read(packagesProvider).requireValue;
  late int? _pct = _current.active?.subscriptionPct;

  /// The occupations offered, with the one of today even when it is offered no more (#744).
  late final _options = {
    ...widget.ref.read(subscriptionLevelsProvider).requireValue.offeredLevels,
    ?_pct,
  }.toList()..sort();

  late final _note = TextEditingController(text: _current.active?.note ?? '');

  /// The rows of the table: the monthly fee always, the others when the deal of today holds
  /// them or once they are added.
  final _rows = <_RowId, _PriceRow>{};

  @override
  void initState() {
    super.initState();
    final deal = _current.active;
    _addRow(_fee, deal?.feeCents);
    if (deal?.overageFeeCents case final cents?) _addRow(_overage, cents);
    if (deal?.discountPercent case final percent?) _addRow(_discount, percent);
    for (final (key, _, _) in _items) {
      if (deal?.itemPrice(key.part.word, key.id) case final cents?) _addRow(key, cents);
    }
  }

  @override
  void dispose() {
    _note.dispose();
    for (final row in _rows.values) {
      row.field.dispose();
    }
    super.dispose();
  }

  /// Every service and package with its row, its name and its price of the catalogue.
  Iterable<(_RowId key, String name, int cents)> get _items => [
    for (final s in _services) ((part: _Part.service, id: s.id), s.name, s.priceCents),
    for (final p in _packages) ((part: _Part.package, id: p.id), p.name, p.priceCents),
  ];

  /// What the tariff says for the row [key]: cents, or a percentage for the discount. Null when it cannot be read: the
  /// fee of another occupation while the fee bands are unread.
  num? _tariffOf(_RowId key) => switch (key.part) {
    _Part.fee => _tariffFee,
    _Part.overage => _current.defaultOverageFeeCents,
    _Part.discount => 0,
    _Part.service || _Part.package => _items.where((item) => item.$1 == key).firstOrNull?.$3,
  };

  /// The tariff's monthly fee for the occupation chosen: today's, or the fee band's of another one.
  int? get _tariffFee {
    final pct = _pct;
    if (pct == null || pct == _current.active?.subscriptionPct) return _current.defaultFeeCents;
    final bands = widget.ref.read(feeBandsProvider).value;
    return bands?.where((band) => band.fromPct < pct && pct <= band.toPct).firstOrNull?.feeCents;
  }

  /// Brings the row [key], filled with what the deal [held] or else with the tariff.
  void _addRow(_RowId key, num? held) {
    final value = held ?? _tariffOf(key);
    _rows[key] = _PriceRow(held: held, field: TextEditingController(text: _typed(key, value)));
  }

  /// [value] of the row [key] as it is typed.
  static String _typed(_RowId key, num? value) => switch (value) {
    null => '',
    _ when key != _discount => centsToMajor(value.toInt()),
    _ when value == value.roundToDouble() => '${value.toInt()}',
    _ => value.toStringAsFixed(1),
  };

  /// What the row [key] says now, or why it cannot be read; neither when it is not there or empty.
  ({num? value, AmountInputProblem? problem}) _read(_RowId key) {
    final text = _rows[key]?.field.text.trim() ?? '';
    if (text.isEmpty) return (value: null, problem: null);
    if (key == _discount) {
      final percent = parseDecimalInput(text, grouping: false);
      return (value: percent, problem: percent == null ? AmountInputProblem.notANumber : null);
    }
    final read = appFormatOf(context).readAmount(text, currency: widget.currency.code, allowNegative: false);
    return (value: read.minor, problem: read.problem);
  }

  /// What the row [key] says now; null when it is not there, empty or cannot be read.
  num? _valueOf(_RowId key) => _read(key).value;

  /// Whether a row holds a text that cannot be read: nothing is sent until it is repaired.
  bool get _unread => _rows.keys.any((key) => _read(key).problem != null);

  /// What the row [key] proposes; null when it is equal to the tariff.
  num? _proposed(_RowId key) {
    final value = _valueOf(key);
    return value == _tariffOf(key) ? null : value;
  }

  /// Takes another occupation: a fee that was the tariff's stays the tariff's.
  void _occupy(int? pct) => setState(() {
    final fee = _rows[_fee]!.field;
    final wasTariff = _read(_fee).problem == null && _proposed(_fee) == null;
    _pct = pct;
    if (wasTariff) fee.text = _typed(_fee, _tariffFee);
  });

  /// What the table says now.
  _Deal _deal() {
    final items = <String, Map<String, int>>{};
    for (final (key, _, _) in _items) {
      if (_proposed(key) case final cents?) {
        (items[key.part.word] ??= {})[key.id] = cents.toInt();
      }
    }
    return (
      feeCents: _proposed(_fee)?.toInt(),
      overageCents: _proposed(_overage)?.toInt(),
      discountPercent: _proposed(_discount)?.toDouble(),
      subscriptionPct: _pct,
      note: _note.text.trim(),
      items: items,
    );
  }

  /// The menu behind [button]: each line of [choices] brings its row.
  Widget _adder(String button, String label, IconData icon, List<(_RowId key, String name)> choices) => Builder(
    builder: (anchor) => TextButton.icon(
      key: ValueKey<String>(button),
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      icon: Icon(icon),
      label: Text(label),
      onPressed: choices.isEmpty
          ? null
          : () => showChoiceMenu<void>(context, anchor: anchor, [
              for (final (key, name) in choices)
                MenuChoice(
                  key: ValueKey('negotiation-add-${_keyOf(key).replaceFirst('item-', '')}'),
                  label: name,
                  onChosen: () => setState(() => _addRow(key, null)),
                ),
            ]),
    ),
  );

  /// Whether amounts carry the word on VAT.
  bool get _chargesVat => widget.ref.watch(businessChargesVatProvider);

  /// [cents] as they are read, with the word on VAT where the business charges it.
  String _price(num cents) {
    final amount = widget.currency.formatMinor(cents.toInt());
    return _chargesVat ? context.l10n.rosterPriceVat(amount) : amount;
  }

  /// The name of each row, in the order of the table.
  Map<_RowId, String> _names(AppLocalizations l10n) => {
    _fee: l10n.negotiationFee,
    for (final (key, name, _) in _items) key: name,
    _overage: l10n.negotiationOverage,
    _discount: l10n.negotiationDiscount,
  };

  /// The row [key] of the table, with the price of now beside the new one.
  Widget _tile(AppLocalizations l10n, _RowId key, String name, _PriceRow row) {
    final percent = key == _discount;
    String said(num value) => percent ? appFormatOf(context).ratePercent(value) : _price(value);
    final tariff = _tariffOf(key);
    final now = row.held ?? (key == _fee ? _current.defaultFeeCents : tariff ?? 0);
    final problem = _read(key).problem;
    final newPrice = _chargesVat ? l10n.rosterPriceVat(l10n.negotiationNewPrice) : l10n.negotiationNewPrice;
    return _PriceRowTile(
      key: ValueKey('negotiation-row-form-${_keyOf(key)}'),
      fieldKey: ValueKey('negotiation-${_keyOf(key)}'),
      name: name,
      now: l10n.negotiationNow(said(now)),
      tariff: tariff == null || row.held == null || row.held == tariff ? null : l10n.negotiationTariff(said(tariff)),
      label: percent ? l10n.negotiationNewDiscount : newPrice,
      unit: percent ? '%' : widget.currency.currencyName,
      field: row.field,
      error: problem == null ? null : amountInputProblemText(l10n, problem, currency: widget.currency.code),
      readOnly: widget.readOnly,
      onChanged: () => setState(() {}),
    );
  }

  /// The two menus that bring a row.
  Widget _adders(AppLocalizations l10n, Map<_RowId, String> names) => Wrap(
    spacing: AppSpacing.sm,
    children: [
      if (_items.isNotEmpty)
        _adder('negotiation-add-service', l10n.negotiationAddService, Icons.add, [
          for (final (key, name, _) in _items)
            if (!_rows.containsKey(key)) (key, name),
        ]),
      _adder('negotiation-add', l10n.sessionTimetableAddShort, Icons.add, [
        for (final key in const [_overage, _discount])
          if (!_rows.containsKey(key)) (key, names[key]!),
      ]),
    ],
  );

  /// The new monthly fee and the button under it.
  List<Widget> _closing(AppLocalizations l10n) {
    final fee = _read(_fee).problem == null ? _valueOf(_fee) ?? _tariffFee : null;
    final unread = _unread;
    final proposesNothing = _proposesNothing(_deal());
    return [
      if (fee != null)
        Text(
          l10n.labelWithValue(l10n.negotiationFee, _price(fee)),
          key: const ValueKey('negotiation-new-fee'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
      if (proposesNothing && !unread) Text(l10n.negotiationNothingDiffers, key: const ValueKey('negotiation-nothing')),
      const SizedBox(height: AppSpacing.sm),
      FilledButton(
        key: const ValueKey('negotiation-submit'),
        onPressed: widget.readOnly || _current.pending != null || proposesNothing || unread
            ? null
            // read on the tap: the note changes nothing that is drawn, and is part of the deal
            : () => Navigator.of(context).pop(_deal()),
        child: Text(l10n.negotiationSubmit),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // The bands say what another occupation costs; the table stands without them.
    widget.ref.watch(feeBandsProvider);
    final names = _names(l10n);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.negotiationProposeHint, style: Theme.of(context).textTheme.bodySmall),
        if (_current.pending != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.negotiationPending,
            key: const ValueKey('negotiation-sheet-pending'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          // what this sheet read is over once the request is: it closes
          widget.waitingDeal(() => Navigator.of(context).pop()),
        ],
        const SizedBox(height: AppSpacing.md),
        AppDropdownField<int?>(
          key: const ValueKey('negotiation-occupation'),
          value: _pct,
          label: l10n.negotiationOccupation,
          helper: l10n.negotiationOccupationHint,
          items: [
            (null, l10n.negotiationKeepCurrent),
            for (final v in _options) (v, appFormatOf(context).ratePercent(v)),
          ],
          onChanged: widget.readOnly ? null : _occupy,
        ),
        for (final MapEntry(:key, value: name) in names.entries)
          if (_rows[key] case final row?) _tile(l10n, key, name, row),
        if (!widget.readOnly) _adders(l10n, names),
        const SizedBox(height: AppSpacing.sm),
        AppTextField(
          key: const ValueKey('negotiation-note'),
          controller: _note,
          label: l10n.invoiceMatchNoteLabel,
          readOnly: widget.readOnly,
        ),
        const SizedBox(height: AppSpacing.lg),
        ..._closing(l10n),
      ],
    );
  }
}

/// One row of the table: what the deal of today [held] for it, and the field with its new price.
class _PriceRow {
  const _PriceRow({required this.held, required this.field});

  final num? held;
  final TextEditingController field;
}

/// A row as it is drawn: what is paid now, and the new price beside it, or under it where there is no room for both.
class _PriceRowTile extends StatelessWidget {
  const _PriceRowTile({
    super.key,
    required this.fieldKey,
    required this.name,
    required this.now,
    required this.tariff,
    required this.label,
    required this.unit,
    required this.field,
    required this.error,
    required this.readOnly,
    required this.onChanged,
  });

  final Key fieldKey;
  final String name;
  final String now;

  /// The price of the tariff, where the deal of today has another.
  final String? tariff;
  final String label;
  final String unit;
  final TextEditingController field;

  /// Why the text of [field] cannot be read; null when it can.
  final String? error;
  final bool readOnly;
  final VoidCallback onChanged;

  // content-fit: the price of now and the field of the new one stand side by side without a wrapped amount
  static const _sideBySide = 400.0;

  @override
  Widget build(BuildContext context) {
    final said = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: Theme.of(context).textTheme.titleSmall),
        Text(now),
        if (tariff case final text?) Text(text, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
    final entry = AppTextField(
      key: fieldKey,
      controller: field,
      label: label,
      error: error,
      readOnly: readOnly,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      suffixText: unit,
      onChanged: (_) => onChanged(),
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: LayoutBuilder(
        builder: (context, room) => room.maxWidth < _sideBySide
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [said, const SizedBox(height: AppSpacing.xs), entry],
              )
            : Row(
                children: [
                  Expanded(child: said),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: entry),
                ],
              ),
      ),
    );
  }
}
