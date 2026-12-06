// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- adding a till of the business, or renaming and switching one off. Whoever manages the sites does it.
// Where the business keeps goods the till is also given the place it sells from: a sale at this till takes goods from
// that place and from every place below it. The till is saved whole, so what the sheet could not read or does not show
// (a place the list no longer offers) is saved as it was read. #4631: its site, its receipt, its drawer and its notes and
// coins are chosen on a new till as on an existing one, and all of it is saved in one command: a refusal names the part
// and leaves the till as it was.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show cashValuesOf, tillCashValues;
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart' show SameIntent;
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/till_drawer_commands.dart';
import '../../domain/till_drawer.dart';
import '../../domain/till_drawer_rules.dart';
import 'drawer_text.dart';

/// The dropdown's value for "the business's selling place": a till that names no place of its own.
const String _businessPlace = '';

/// Opens the sheet for a new till (null [till]) or an existing one; true when it was saved. #4511: an existing till of a
/// [currency] the reference lists picks the notes and coins its drawer carries. With [offerSellingPlace] the places a
/// till may be given are read first; when they cannot be read the sheet says so, offers to ask again and saves the till
/// with the place it has.
Future<bool> showTillEditSheet(
  BuildContext context,
  TillDrawerCommands commands, {
  DrawerTill? till,
  String currency = '',
  List<TillDrawerTransport> drawers = const [TillDrawerTransport.none],
  bool offerSellingPlace = false,
}) async {
  final l10n = context.l10n;
  final fields = FormControllers({'name': till?.name ?? ''});
  final intent = SameIntent();
  var active = till?.active ?? true;
  final all = cashValuesOf(currency);
  final before = till == null ? all : tillCashValues(currency, till.denominations);
  final carried = {...before};
  final keepsOne = ValueNotifier(false);
  final choices = _TillChoices(till);
  var site = till?.siteId;
  final sites = commands.siteNames;
  final place = _SellingPlaceChoice(commands, till);
  if (offerSellingPlace) await place.read();
  if (!context.mounted) return false;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: till == null ? l10n.tillDrawerTillNewTitle : l10n.tillDrawerEditTill,
      submitLabel: l10n.tillDrawerTillSave,
      submitKey: const ValueKey('drawer-till-save'),
      onDispose: () {
        fields.dispose();
        keepsOne.dispose();
      },
      validate: () => drawerFieldErrors(l10n, checkTillName(fields.text('name'))),
      onSubmit: () async {
        try {
          final settings = TillSettingsEdit(
            denominations: _carriedEdit(all, before, carried),
            receiptOffer: choices.offerEdit,
            drawerTransport: choices.drawerEdit,
          );
          await commands.saveTill(
            requestId: intent.idFor('${fields.text('name')}|$active|${place.id ?? ''}|${site ?? ''}|${choices.key}|${carried.join(',')}'),
            till: DrawerTillEdit(
              tillId: till?.id,
              name: fields.text('name'),
              siteId: site,
              active: active,
              sellingPlaceId: place.id,
              settings: settings,
            ),
          );
          return null;
        } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the till drawer refused', error: e, stackTrace: st);
          return drawerProblemText(l10n, e);
        }
      },
      builder: (context, refresh) => [
        AppTextField(
          key: const ValueKey('drawer-till-name'),
          controller: fields['name'],
          fieldKey: 'name',
          label: l10n.tillDrawerTillName,
          maxLength: kTillNameMaxLength,
          autofocus: true,
        ),
        if (sites.isNotEmpty || site != null) ...[
          const FormGap(),
          AppDropdownField<String>(
            key: const ValueKey('drawer-till-site'),
            label: l10n.stockPlaceKindSite,
            value: site ?? _noSite,
            items: [
              (_noSite, l10n.tillDrawerTillNoSite),
              for (final e in sites.entries) (e.key, e.value),
              // the site the till has, when the list no longer names it: shown and saved as it was read
              if (site case final held? when !sites.containsKey(held)) (held, l10n.tillDrawerSellingPlaceStored),
            ],
            onChanged: (v) {
              site = v == null || v == _noSite ? null : v;
              refresh();
            },
          ),
        ],
        ...place.fields(context, refresh),
        if (till != null)
          AppSwitchRow(
            key: const ValueKey('drawer-till-active'),
            title: l10n.tillDrawerTillActive,
            value: active,
            onChanged: (v) {
              active = v;
              refresh();
            },
          ),
        ...choices.pickers(context, refresh, drawers),
        if (all.isNotEmpty) ..._carriedRows(context, currency, all, carried, keepsOne, refresh),
      ],
    ),
  );
}

/// The site dropdown's value for "no site".
const String _noSite = '';

/// #4511 -- the notes and coins the drawer carries, sent only when they changed; all of them is none (an empty list).
List<int>? _carriedEdit(List<int> all, List<int> before, Set<int> carried) {
  if (all.isEmpty || _same(carried, before)) return null;
  return carried.length == all.length ? const [] : [for (final v in all) if (carried.contains(v)) v];
}

/// #4668 -- the place a till sells from: read when the sheet opens, picked, and saved with the till. When the places
/// cannot be read the sheet says so and offers to ask again; the till is then saved with the place it has.
class _SellingPlaceChoice {
  _SellingPlaceChoice(this._commands, DrawerTill? till) : id = till?.sellingPlaceId;

  final TillDrawerCommands _commands;

  /// The place picked; null is the business's selling place.
  String? id;
  TillSellingPlaces? _places;
  Object? _error;

  Future<void> read() async {
    try {
      _places = await _commands.sellingPlaces();
      _error = null;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the places a till may sell from were not read', error: e, stackTrace: st);
      _error = e;
    }
  }

  List<Widget> fields(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    if (_error case final error?) {
      return [
        const FormGap(),
        ReadFailureBanner(
          error: error,
          retryKey: const ValueKey('drawer-till-places-retry'),
          onRetry: () => unawaited(read().whenComplete(refresh)),
        ),
      ];
    }
    final offered = _places;
    if (offered == null) return const [];
    return [
      const FormGap(),
      AppDropdownField<String>(
        key: const ValueKey('drawer-till-selling-place'),
        label: l10n.tillDrawerSellingPlace,
        value: id ?? _businessPlace,
        items: [
          (_businessPlace, l10n.tillDrawerSellingPlaceBusiness(offered.defaultCode)),
          for (final p in offered.places) (p.id, p.label),
          // the place the till has, when the list no longer offers it: shown and saved as it was read
          if (id case final stored? when !offered.places.any((p) => p.id == stored)) (stored, l10n.tillDrawerSellingPlaceStored),
        ],
        onChanged: (v) {
          id = v == null || v == _businessPlace ? null : v;
          refresh();
        },
      ),
      const FormGap.small(),
      Text(l10n.tillDrawerSellingPlaceNote, style: Theme.of(context).textTheme.bodySmall),
    ];
  }
}

/// The receipt and drawer pickers' choice of none of the till's own: the device's printer setting decides.
const _device = 'device';

/// #4366 / #4368 -- what an existing till offers of the receipt and what opens its cash drawer, each 'device' for none of
/// its own: picked in the sheet, saved only when changed.
class _TillChoices {
  _TillChoices(DrawerTill? till)
    : _offerBefore = till?.receiptOffer?.name ?? _device,
      _drawerBefore = till?.drawerTransport?.name ?? _device {
    offer = _offerBefore;
    drawer = _drawerBefore;
  }

  final String _offerBefore;
  final String _drawerBefore;
  late String offer;
  late String drawer;

  /// #4631 -- what the save sets: each only when it changed, 'device' giving it back to the device.
  ({TillReceiptOffer? to})? get offerEdit => offer == _offerBefore ? null : (to: TillReceiptOffer.of(offer));
  ({TillDrawerTransport? to})? get drawerEdit => drawer == _drawerBefore ? null : (to: TillDrawerTransport.of(drawer));

  /// The choices as one word, for the save's request id.
  String get key => '$offer|$drawer';

  List<Widget> pickers(BuildContext context, VoidCallback refresh, List<TillDrawerTransport> drawers) {
    final l10n = context.l10n;
    final hint = Theme.of(context).textTheme.bodySmall;
    return [
      const FormGap(),
      AppDropdownField<String>(
        key: const ValueKey('drawer-till-receipt'),
        label: l10n.tillDrawerTillReceipt,
        value: offer,
        items: [
          (_device, l10n.tillDrawerTillReceiptDevice),
          (TillReceiptOffer.print.name, l10n.tillDrawerTillReceiptPrint),
          (TillReceiptOffer.share.name, l10n.tillDrawerTillReceiptShare),
          (TillReceiptOffer.none.name, l10n.tillDrawerTillReceiptNone),
        ],
        onChanged: (v) {
          offer = v ?? _device;
          refresh();
        },
      ),
      Text(l10n.tillDrawerTillReceiptHint, style: hint),
      const FormGap(),
      AppDropdownField<String>(
        key: const ValueKey('drawer-till-drawer'),
        label: l10n.tillDrawerTillDrawer,
        value: drawer,
        items: [
          (_device, l10n.tillDrawerTillDrawerDevice),
          // a transport the till already names stays offered, though its feature went off since
          for (final t in {...drawers, ?TillDrawerTransport.of(_drawerBefore)}) (t.name, _drawerName(l10n, t)),
        ],
        onChanged: (v) {
          drawer = v ?? _device;
          refresh();
        },
      ),
      Text(l10n.tillDrawerTillDrawerHint, style: hint),
    ];
  }
}

String _drawerName(AppLocalizations l10n, TillDrawerTransport t) => switch (t) {
  TillDrawerTransport.none => l10n.tillDrawerTillDrawerNone,
  TillDrawerTransport.printer => l10n.tillDrawerTillDrawerPrinter,
  TillDrawerTransport.terminal => l10n.tillDrawerTillDrawerTerminal,
};

bool _same(Set<int> a, List<int> b) => a.length == b.length && b.every(a.contains);

/// #4511 -- the notes and coins a till's drawer carries, one switch each; a drawer keeps at least one, and #4631 says so
/// when the last one is switched off.
List<Widget> _carriedRows(
  BuildContext context,
  String currency,
  List<int> all,
  Set<int> carried,
  ValueNotifier<bool> keepsOne,
  VoidCallback refresh,
) {
  final l10n = context.l10n;
  return [
    const FormGap(),
    Text(l10n.tillDrawerTillNotes, style: Theme.of(context).textTheme.titleSmall),
    Text(l10n.tillDrawerTillNotesHint, style: Theme.of(context).textTheme.bodySmall),
    for (final v in all)
      AppSwitchRow(
        key: ValueKey('drawer-till-note-$v'),
        title: appFormatOf(context).moneyIn(currency).formatMinor(v),
        value: carried.contains(v),
        onChanged: (on) {
          keepsOne.value = !on && carried.length == 1 && carried.contains(v);
          if (on) {
            carried.add(v);
          } else if (carried.length > 1) {
            carried.remove(v);
          }
          refresh();
        },
      ),
    if (keepsOne.value)
      Text(
        key: const ValueKey('drawer-till-notes-keep-one'),
        l10n.tillDrawerTillNotesKeepOne,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
  ];
}
