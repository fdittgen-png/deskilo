// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4472 -- what a till board is for, chosen by the owner on Settings › Devices: a till, or the price tag of one item
// the business sells. The item is picked from the business's sellable items; the server checks it is one of them.
// #4473 -- or the seat display of one place on the business's plan; #4761 -- or the kiosk of one level of it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/device_board.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/places/plan_places.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/place_choice/place_choice_field.dart';
import '../../../../core/ui/place_choice/place_tree.dart';
import '../../providers/money_providers.dart' show servicesProvider;
import 'till_board_list.dart' show tillBoardFailureText;

const _itemField = 'item';
const _placeField = 'place';
const _levelField = 'level';

/// What the owner chose for a board: its purpose, and the item of a price tag, the place of a seat display or the level
/// of a kiosk.
typedef TillBoardChoice = ({TillBoardPurpose purpose, String? itemId, TillBoardPlace? place});

/// #4472, #4473, #4761 -- keeps the owner's [choice] for the board [boardId]: a kiosk's level, a seat display's place, or
/// a till's or price tag's purpose. #5127: also from the port the board is plugged into (Configure).
Future<void> saveTillBoardChoice(TillBoardPort port, String boardId, TillBoardChoice choice) async {
  if (choice.purpose == TillBoardPurpose.kiosk && choice.place != null) {
    await port.setKiosk(boardId, choice.place!);
  } else if (choice.place case final TillBoardPlace place) {
    await port.setPlace(boardId, place);
  } else {
    await port.setPurpose(boardId, choice.purpose, itemId: choice.itemId);
  }
}

/// The line a board's card shows for its purpose: nothing for a till, the item for a price tag.
String? tillBoardPurposeLine(BuildContext context, TillBoard board) => switch (board.purpose) {
  TillBoardPurpose.till => null,
  TillBoardPurpose.priceTag => switch (board.tagItemName) {
    final String name => context.l10n.devicePairingPriceTagOf(name),
    null => context.l10n.devicePairingPriceTagNoItem,
  },
  TillBoardPurpose.seatDisplay => switch (board.place) {
    final TillBoardPlace p => context.l10n.devicePairingSeatOf(p.label),
    null => context.l10n.devicePairingSeatNoPlace,
  },
  TillBoardPurpose.kiosk => switch (board.place) {
    final TillBoardPlace p => context.l10n.devicePairingKioskOf(p.label),
    null => context.l10n.devicePairingKioskNoLevel,
  },
};

/// Opens the purpose of [board]; [save] sends the choice (the item only for a price tag, the place only for a seat
/// display, the level only for a kiosk) and throws the server's refusal. True when it was saved.
Future<bool> showTillBoardPurposeSheet(
  BuildContext context, {
  required TillBoard board,
  required Future<void> Function(TillBoardChoice choice) save,
}) {
  final l10n = context.l10n;
  var purpose = board.purpose;
  String? item = board.tagItemId;
  TillBoardPlace? place = board.purpose == TillBoardPurpose.seatDisplay ? board.place : null;
  TillBoardPlace? level = board.purpose == TillBoardPurpose.kiosk ? board.place : null;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.devicePairingPurpose,
      submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
      submitKey: const ValueKey('device-board-purpose-save'),
      validate: () => switch (purpose) {
        TillBoardPurpose.priceTag when item == null => {_itemField: l10n.devicePairingPurposeItemRequired},
        TillBoardPurpose.seatDisplay when place == null => {_placeField: l10n.devicePairingPurposePlaceRequired},
        TillBoardPurpose.kiosk when level == null => {_levelField: l10n.devicePairingPurposeLevelRequired},
        _ => const {},
      },
      onSubmit: () async {
        try {
          await save((
            purpose: purpose,
            itemId: purpose == TillBoardPurpose.priceTag ? item : null,
            place: switch (purpose) {
              TillBoardPurpose.seatDisplay => place,
              TillBoardPurpose.kiosk => level,
              _ => null,
            },
          ));
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.log(TraceLevel.info, 'till', 'a board purpose not saved', error: e, stackTrace: st);
          return tillBoardFailureText(l10n, e);
        }
      },
      builder: (context, refresh) => [
        AppChoiceChips<TillBoardPurpose>(
          key: const ValueKey('device-board-purpose'),
          choices: [
            AppChoice(
              value: TillBoardPurpose.till,
              label: l10n.tillTitle,
              key: const ValueKey('device-board-purpose-till'),
            ),
            AppChoice(
              value: TillBoardPurpose.priceTag,
              label: l10n.devicePairingPurposePriceTag,
              key: const ValueKey('device-board-purpose-tag'),
            ),
            AppChoice(
              value: TillBoardPurpose.seatDisplay,
              label: l10n.devicePairingPurposeSeat,
              key: const ValueKey('device-board-purpose-seat'),
            ),
            AppChoice(
              value: TillBoardPurpose.kiosk,
              label: l10n.memberKioskLabel,
              key: const ValueKey('device-board-purpose-kiosk'),
            ),
          ],
          selected: purpose,
          onSelected: (v) {
            purpose = v;
            refresh();
          },
        ),
        if (purpose == TillBoardPurpose.priceTag) ...[
          const FormGap(),
          _ItemPicker(
            key: const ValueKey('device-board-purpose-items'),
            value: item,
            onChanged: (v) {
              item = v;
              refresh();
            },
          ),
        ],
        if (purpose == TillBoardPurpose.seatDisplay) ...[
          const FormGap(),
          _PlacePicker(
            key: const ValueKey('device-board-purpose-places'),
            value: place,
            onChanged: (v) {
              place = v;
              refresh();
            },
          ),
        ],
        if (purpose == TillBoardPurpose.kiosk) ...[
          const FormGap(),
          _PlacePicker(
            key: const ValueKey('device-board-purpose-levels'),
            levelsOnly: true,
            value: level,
            onChanged: (v) {
              level = v;
              refresh();
            },
          ),
        ],
      ],
    ),
  );
}

/// The business's sellable items, by name; a chosen item no longer among them is not offered.
class _ItemPicker extends ConsumerWidget {
  const _ItemPicker({super.key, required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final standIn = readsStandIn(ref, [servicesProvider], settled: true);
    if (standIn != null) return standIn;
    final items = [
      for (final s in ref.watch(servicesProvider).requireValue)
        if (s.active && s.sellable) (s.id, s.name),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    return AppDropdownField<String>(
      key: const ValueKey('device-board-purpose-item'),
      label: context.l10n.devicePairingPurposeItem,
      value: items.any((i) => i.$1 == value) ? value : null,
      items: items,
      error: FormErrorsScope.maybeOf(context)?.errors[_itemField],
      onChanged: (v) {
        FormErrorsScope.maybeOf(context)?.onEdit(_itemField);
        onChanged(v);
      },
    );
  }
}

/// #4473 -- the place on the business's plan a seat display shows. #4761 -- [levelsOnly]: the levels alone, for a kiosk.
class _PlacePicker extends StatelessWidget {
  const _PlacePicker({super.key, required this.value, required this.onChanged, this.levelsOnly = false});

  final TillBoardPlace? value;
  final ValueChanged<TillBoardPlace?> onChanged;
  final bool levelsOnly;

  @override
  Widget build(BuildContext context) => PlaceChoiceField(
    look: PlaceLineLook(
      keyPrefix: levelsOnly ? 'device-board-purpose-level' : 'device-board-purpose-place',
      nameOf: (_) => value?.label,
    ),
    label: levelsOnly ? context.l10n.devicePairingPurposeLevel : context.l10n.devicePairingPurposePlace,
    kinds: levelsOnly
        ? const {PlaceKind.level}
        : const {PlaceKind.level, PlaceKind.office, PlaceKind.desk, PlaceKind.seat},
    chosen: switch (value) {
      final place? => (kind: place.kind, id: place.id),
      null => null,
    },
    problemKey: levelsOnly ? _levelField : _placeField,
    onChanged: (p) => onChanged(p == null ? null : TillBoardPlace(kind: p.kind.name, id: p.id, label: p.path)),
  );
}
