// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery sheet: a quantity per goods line still to deliver, each starting with what is left. A line of an order that
// may not leave in parts is filled and locked, and says why; when only that line is stopped, and not the whole order, it
// may be left for a later delivery. Lines that go to different addresses stand under their address, and each address gets
// a delivery of its own. The rules of a typed quantity are the domain's (goods_delivery.dart); the server
// decides again and its refusal is worded by the goods delivery's table (goods_delivery_refusal_words.dart).
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart' show SameIntent;
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/delivery_destination.dart';
import '../domain/document_handover.dart' show HandoverAddress;
import '../domain/order_delivery.dart';
import '../providers/goods_delivery_providers.dart';
import 'goods_delivery_picks.dart';
import 'goods_delivery_unit_codes.dart';
import 'goods_delivery_when_where.dart';
import 'orders/order_shipment_reader.dart';
import 'orders/partial_delivery_field.dart' show partialDeliverySourceText;
import 'widgets/document_handover_lines.dart' show handoverAddressText, shownHandoverAddress;

/// Opens the sheet over the lines [open] of [document]; [delivery] is what the server says of an order's lines (null for an
/// invoice and a quote); [destinations] is the address each line goes to. True when the delivery was made.
Future<bool> showGoodsDeliverySheet(
  BuildContext context, {
  required ({String workspaceId, GoodsDeliverySource source, String sourceId}) document,
  required List<DeliverableLine> open,
  required OrderDelivery? delivery,
  Map<String, HandoverAddress> destinations = const {},
}) async {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final form = _DeliveryForm(document, open, delivery, deliveryGroups(open, destinations));
  final done = await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.goodsDeliverSheetTitle,
      submitLabel: l10n.goodsDeliverAction,
      submitKey: const ValueKey('goods-deliver-submit'),
      onDispose: form.dispose,
      validate: () => {..._deliveryFieldErrors(l10n, open, form.outcome), ...form.goodsErrors(ref, l10n, format)},
      onSubmit: () => form.submit(ref, l10n),
      builder: (context, refresh) => [
        ?OrderShipmentReader.ofDelivery(
          workspaceId: document.workspaceId,
          source: document.source,
          sourceId: document.sourceId,
        ),
        // the days, the places and the tracked lines are read while the sheet is open already
        Consumer(
          builder: (context, ref, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: form.allFields(context, ref, l10n, refresh),
          ),
        ),
      ],
    ),
  );
  if (done && context.mounted) {
    final labels = form.labels;
    AppSnack.success(
      context,
      l10n.goodsDeliverDone,
      action: labels == null
          ? null
          : SnackBarAction(
              key: const ValueKey('goods-deliver-print-labels'),
              label: l10n.printLabelsAction,
              onPressed: () {
                if (context.mounted) unawaited(labels(context));
              },
            ),
    );
  }
  return done;
}

/// What a person names on the lines: our own lots and pieces, and the codes the customer asks for.
typedef _NamedLines = ({Map<String, LineTracking> tracked, Map<String, UnitCodesAsked> asked});

/// The state of one open sheet: a quantity per line, the stopped lines left for a later delivery, and the addresses whose
/// delivery is made already, when the one to another address was refused after it.
class _DeliveryForm {
  _DeliveryForm(this.document, this.open, this.delivery, this.groups) {
    // each field starts with what is left, selected so that typing replaces it; a line that stays is cleared
    for (final r in open) {
      fields[r.lineId].text = r.left.text;
      _selectAll(fields[r.lineId]);
    }
  }

  final ({String workspaceId, GoodsDeliverySource source, String sourceId}) document;
  final List<DeliverableLine> open;
  final OrderDelivery? delivery;

  /// The lines by the address they go to.
  final List<DeliveryGroup> groups;
  final fields = FormControllers();
  final _when = DeliveryWhenWhere();
  final _goods = DeliveryPickFields();
  final _codes = DeliveryUnitCodeFields();
  final _reached = <String>{};
  final _later = <String>{};
  final _made = <int>{};

  /// One intent per address, so a delivery sent again after a lost answer is the same one.
  late final _intents = [for (final _ in groups) SameIntent()];

  /// What the sheet would send, or each line's problem.
  DeliveryDraftOutcome get outcome => checkDelivery(open, {
    for (final (i, group) in groups.indexed)
      if (!_made.contains(i))
        for (final r in group.lines) r.lineId: _later.contains(r.lineId) ? '' : fields[r.lineId].text,
  });

  /// Prints a label for each code of the deliveries made; null when they bear none, or where no labels are printed.
  Future<void> Function(BuildContext context)? labels;
  final _units = <({String name, String code})>[];

  /// Keeps the codes that left with [extras], so that their labels can be printed from the notice.
  void _keepLabels(WidgetRef ref, DeliveryExtras extras) {
    for (final MapEntry(key: line, value: codes) in extras.unitCodes.entries) {
      _units.addAll([for (final code in codes) (name: _labelOf(line), code: code)]);
    }
    final printer = ref.read(unitLabelPrinterProvider);
    if (printer != null && _units.isNotEmpty) labels = (context) => printer(context, _units);
  }

  /// Lets go of every field.
  void dispose() {
    fields.dispose();
    _goods.dispose();
    _codes.dispose();
  }

  /// The tracked lines that are delivered now, as [facts] say them.
  Map<String, LineTracking> _tracked(DeliveryFacts facts) => {
    for (final (i, group) in groups.indexed)
      if (!_made.contains(i))
        for (final r in group.lines)
          if (!_later.contains(r.lineId)) r.lineId: ?facts.lines[r.lineId],
  };

  /// What the document's facts say, nothing while they are not read.
  DeliveryFacts _facts(WidgetRef ref) => ref.read(goodsDeliveryFactsProvider(document)).settled ?? const DeliveryFacts(); // empty-ok: the server decides without them

  /// The lines this delivery takes out; all that are open while nothing is typed, so that the place stays said meanwhile.
  Iterable<String> get _leaving {
    final sent = outcome.lines.keys;
    return sent.isEmpty ? open.map((r) => r.lineId) : sent;
  }

  /// The quantities [sent] of each address whose delivery is still to make: each of them is a delivery of its own.
  Iterable<Map<String, ExactQuantity>> _deliveries(Map<String, ExactQuantity> sent) => [
    for (final (i, group) in groups.indexed)
      if (!_made.contains(i)) {for (final r in group.lines) r.lineId: ?sent[r.lineId]},
  ];

  /// The problems of the day, of the place, of the customer's codes and of the scanned goods, under their fields.
  Map<String, String> goodsErrors(WidgetRef ref, AppLocalizations l10n, AppFormat format) {
    final sent = outcome.lines;
    final asked = _facts(ref).unitCodes;
    _codes.takeTyped(asked.keys.where(sent.containsKey));
    return {
      for (final lines in _deliveries(sent)) ..._codes.problems(l10n, lines, asked),
      deliveryDayField: ?_when.problem(l10n),
      deliveryPlaceField: ?_when.placeProblem(l10n, _facts(ref), _leaving),
      if (ref.read(deliveryScannerProvider) != null)
        for (final MapEntry(:key, :value) in _tracked(_facts(ref)).entries)
          if (sent[key] case final quantity?) key: ?_goods.problem(l10n, format, key, value, quantity),
    };
  }

  /// What the delivery of [lines] says beyond its quantities, with the place [placeId] when it is not the usual one and the
  /// customer's codes on the lines [asked] that want them.
  DeliveryExtras _extras(Iterable<String> lines, String? placeId, Map<String, UnitCodesAsked> asked) => DeliveryExtras(
    day: _when.day,
    placeId: placeId,
    picks: {
      for (final line in lines)
        if (_goods.toSend(line) case final named when named.isNotEmpty) line: named,
    },
    unitCodes: {
      for (final line in lines)
        if (asked.containsKey(line))
          if (_codes.entries.of(line) case final codes when codes.isNotEmpty) line: codes,
    },
  );

  /// The name of the line [lineId].
  String _labelOf(String lineId) => open.where((r) => r.lineId == lineId).firstOrNull?.label ?? '';

  /// Sends a delivery per address; null when all were made, else the sentence to show.
  Future<String?> submit(
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final typed = outcome;
    if (typed.empty) return l10n.goodsDeliverNothing;
    if (!typed.ok) return null; // the fields say it
    // the deliveries, the order, the list of orders and its counts change together, and the goods leave the stock; an
    // invoice's page and the list it was opened from are read again with them
    final saves = SavedTables(ref, [
      'goods_deliveries',
      'stock_movements',
      if (document.source == GoodsDeliverySource.invoice) 'invoices',
    ]);
    // one place for every address: what was said in the sheet, however many of the deliveries are made already
    final placeId = _when.placeFor(_facts(ref), _leaving)?.id;
    try {
      for (final (i, group) in groups.indexed) {
        final lines = {for (final r in group.lines) r.lineId: ?typed.lines[r.lineId]};
        if (lines.isEmpty) continue;
        final extras = _extras(lines.keys, placeId, _facts(ref).unitCodes);
        final requestId = _intents[i].idFor('${deliveryLinesJson(lines, extras.picks, extras.unitCodes)}${extras.day ?? ''}${extras.placeId ?? ''}');
        Future<void> deliver() => sentRequests.send(
          requestId,
          () => ref
              .read(goodsDeliveryPortProvider)
              .deliver(
                document.workspaceId,
                document.source,
                document.sourceId,
                lines: lines,
                requestId: requestId,
                extras: extras,
              ),
        );
        await (_made.isEmpty ? deliver() : afterFirstWrite(deliver));
        _made.add(i);
        _keepLabels(ref, extras);
      }
      await saves.readAgain();
      return null;
    } on Object catch (e, st) {
      // a delivery to another address may be made already, or somebody else delivered meanwhile
      unawaited(saves.refresh());
      TraceLogger.instance.warn('money', 'a delivery was not made', error: e, stackTrace: st);
      final (:code, :details) = refusalCodeOf(e);
      return _codes.refusal(l10n, code, details, _labelOf) ??
          _goods.refusal(l10n, code, details, _labelOf) ??
          knownRefusalText(l10n, e) ?? l10n.goodsDeliveryRefusalNotDeliverable;
    }
  }

  /// The day and the place, the scan field when a line is tracked, then every line's fields; under the address they go to
  /// when there are several.
  List<Widget> allFields(BuildContext context, WidgetRef ref, AppLocalizations l10n, VoidCallback refresh) {
    final facts = ref.watch(goodsDeliveryFactsProvider(document)).settled ?? const DeliveryFacts(); // empty-ok: the sheet of an untracked delivery
    final scanner = ref.watch(deliveryScannerProvider);
    final tracked = scanner == null ? const <String, LineTracking>{} : _tracked(facts);
    final sent = outcome.lines;
    return [
      ..._when.fields(
        context,
        facts: facts,
        lineIds: _leaving,
        usual: ref.watch(goodsLeaveFromProvider),
        refresh: refresh,
        onPlace: (place) {
          _goods.moveTo(place);
          refresh();
        },
      ),
      const FormGap(),
      if (!ref.watch(deliveryCodesReadableProvider)) ...[
        if (facts.needsPieces(tracked.keys.where(_leaving.contains))) ...[
          Text(l10n.goodsDeliverPiecesNeedStock, key: const ValueKey('goods-deliver-need-stock')),
          const FormGap(),
        ],
      ] else if (scanner != null && tracked.values.any((t) => !t.named)) ...[
        // a line that names both has a heading over each field, so that nobody scans one into the other
        if (tracked.keys.any(facts.unitCodes.containsKey)) ...[
          Text(
            l10n.goodsDeliverOwnGoodsHeading,
            key: const ValueKey('goods-deliver-own-heading'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const FormGap.small(),
        ],
        ..._goods.scanFields(
          l10n,
          scanner,
          tracked,
          about: (quantityOf: (line) => sent[line], labelOf: _labelOf),
          // while the place is still to be said, no piece is refused for lying elsewhere
          placeId: _when.placeFor(facts, _leaving)?.id ?? (facts.mustChoose(_leaving) ? null : facts.salePlace?.id),
          refresh: refresh,
        ),
      ],
      ..._lines(context, l10n, (tracked: tracked, asked: facts.unitCodes), refresh),
    ];
  }

  /// The lines, each with what was scanned for it and the customer's codes it asks for.
  List<Widget> _lines(BuildContext context, AppLocalizations l10n, _NamedLines named, VoidCallback refresh) => [
    if (groups.length > 1) ...[
      Text(l10n.goodsDeliverSeveralAddresses, key: const ValueKey('goods-deliver-several')),
      const FormGap(),
    ],
    for (final (i, group) in groups.indexed) ...[
      if (groups.length > 1) ...[
        Consumer(
          builder: (context, ref, _) => Text(
            _groupTitle(ref, l10n, group.to),
            key: ValueKey('goods-deliver-to-$i'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        const FormGap.small(),
      ],
      if (_made.contains(i))
        Text(l10n.goodsDeliverDone, key: ValueKey('goods-deliver-made-$i'))
      else
        for (final line in group.lines) ...[
          ...lineFields(l10n, line, refresh),
          if (named.tracked[line.lineId] case final how?)
            ..._goods.underLine(context, l10n, line.lineId, how, outcome.lines[line.lineId], refresh),
          if (named.asked[line.lineId] case final asked? when !_later.contains(line.lineId))
            ..._codes.underLine(context, l10n, line.lineId, asked, outcome.lines[line.lineId], (
              together: group.lines.map((r) => r.lineId).where(outcome.lines.containsKey).where(named.asked.containsKey),
              headed: named.tracked.containsKey(line.lineId),
              refresh: refresh,
            )),
        ],
    ],
  ];

  /// The address a group of lines goes to, in words.
  String _groupTitle(WidgetRef ref, AppLocalizations l10n, HandoverAddress? to) => to == null
      ? l10n.goodsDeliverNoAddress
      : l10n.handoverAddressLine(handoverAddressText(l10n, shownHandoverAddress(ref)(to)));

  /// The quantity of [r], locked when no part of the line may leave, with the choice to leave it for later when the rest
  /// of the order may go without it.
  List<Widget> lineFields(AppLocalizations l10n, DeliverableLine r, VoidCallback refresh) {
    final stopped = switch (delivery?.line(r.lineId)) {
      final line? when !line.partial.allowed => line,
      _ => null,
    };
    final left = l10n.goodsLineLeft(r.left.text, r.ordered.text);
    return [
      if (stopped != null && !stopped.together && open.length > 1)
        AppCheckbox(
          key: ValueKey('goods-deliver-now-${r.lineId}'),
          title: l10n.goodsDeliverLineNow(r.label),
          value: !_later.contains(r.lineId),
          onChanged: (now) {
            now ? _later.remove(r.lineId) : _later.add(r.lineId);
            refresh();
          },
        ),
      if (!_later.contains(r.lineId)) ...[
        AppTextField(
          key: ValueKey('goods-deliver-${r.lineId}'),
          controller: fields[r.lineId],
          fieldKey: r.lineId,
          label: '${r.label} · ${l10n.goodsDeliverQuantity}',
          helper: stopped == null
              ? left
              : '$left · ${l10n.goodsLineWhole(partialDeliverySourceText(l10n, stopped.partial))}',
          readOnly: stopped != null,
          // a tap places the cursor and so drops the selection: the first one into a field selects it again
          onTap: () {
            if (_reached.add(r.lineId)) _selectAll(fields[r.lineId]);
          },
          // the pieces a line needs follow its quantity
          onChanged: (_) => refresh(),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
        ),
        const FormGap(),
      ],
    ];
  }
}

/// Selects the whole text of [field].
void _selectAll(TextEditingController field) =>
    field.selection = TextSelection(baseOffset: 0, extentOffset: field.text.length);

/// Each line's problem as words under its own field.
Map<String, String> _deliveryFieldErrors(
  AppLocalizations l10n,
  List<DeliverableLine> lines,
  DeliveryDraftOutcome outcome,
) => {
  for (final MapEntry(:key, :value) in outcome.problems.entries)
    key: switch (value) {
      DeliveryLineProblem.malformed => l10n.goodsDeliverMalformed,
      DeliveryLineProblem.negative => l10n.goodsDeliverNegative,
      DeliveryLineProblem.moreThanLeft => l10n.goodsDeliverMoreThanLeft(
        lines.firstWhere((l) => l.lineId == key).left.text,
      ),
    },
};
