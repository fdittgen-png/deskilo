// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4472 -- what a till board is for, chosen by the owner on Settings › Devices: a till, or the price tag of one item
// the business sells. The item is picked from the business's sellable items; the server checks it is one of them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/connected_boards_provider.dart';
import '../../../../core/devices/device_board.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../providers/money_providers.dart' show servicesProvider;
import 'till_board_list.dart' show tillBoardFailureText;

const _itemField = 'item';

/// The line a board's card shows for its purpose: nothing for a till, the item for a price tag.
String? tillBoardPurposeLine(BuildContext context, TillBoard board) => switch (board.purpose) {
  TillBoardPurpose.till => null,
  TillBoardPurpose.priceTag => switch (board.tagItemName) {
    final String name => context.l10n.devicePairingPriceTagOf(name),
    null => context.l10n.devicePairingPriceTagNoItem,
  },
};

/// Opens the purpose of [board]; true when it was saved.
Future<bool> showTillBoardPurposeSheet(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required TillBoard board,
}) {
  final l10n = context.l10n;
  var purpose = board.purpose;
  String? item = board.tagItemId;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.devicePairingPurpose,
      submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
      submitKey: const ValueKey('device-board-purpose-save'),
      validate: () => purpose == TillBoardPurpose.priceTag && item == null
          ? {_itemField: l10n.devicePairingPurposeItemRequired}
          : const {},
      onSubmit: () async {
        try {
          await ref
              .read(tillBoardPortProvider)
              .setPurpose(board.id, purpose, itemId: purpose == TillBoardPurpose.priceTag ? item : null);
          ref.invalidate(connectedTillBoardsProvider(workspaceId));
          return null;
        } on TillBoardRefused catch (e, st) {
          TraceLogger.instance.log(TraceLevel.info, 'till', 'a board purpose refused', error: e, stackTrace: st);
          return e.reason == TillBoardRefusal.item ? l10n.devicePairingItemRefused : tillBoardFailureText(l10n, e);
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
              label: l10n.devicePairingPurposeTill,
              key: const ValueKey('device-board-purpose-till'),
            ),
            AppChoice(
              value: TillBoardPurpose.priceTag,
              label: l10n.devicePairingPurposePriceTag,
              key: const ValueKey('device-board-purpose-tag'),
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
            value: item,
            onChanged: (v) {
              item = v;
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
  const _ItemPicker({required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = [
      for (final s in [...?ref.watch(servicesProvider).value])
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
