// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4689 -- Settings › Devices at the desk: the business's till boards as a table (the board, its till, what it is for,
// whether it is connected and when the server last heard from it); a row opens the board's record. Cards on a phone.
import 'package:flutter/material.dart';

import '../../../../core/devices/device_board.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../l10n/app_localizations.dart';

class TillBoardsTable extends StatelessWidget {
  const TillBoardsTable({super.key, required this.boards, required this.onOpen});

  final List<TillBoard> boards;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RecordsTable<TillBoard>(
      tableId: 'till-boards',
      rows: boards,
      keyOf: (b) => b.id,
      searchText: (b) => [b.shortId, b.profile?.model ?? '', b.tillName, _purpose(l10n, b)].join(' '),
      onOpen: (b) => onOpen(b.id),
      empty: EmptyState(
        key: const ValueKey('device-pairing-none'),
        icon: Icons.point_of_sale_outlined,
        title: l10n.devicePairingNone,
      ),
      columns: [
        RecordColumn(
          id: 'board',
          label: l10n.devicesColBoard,
          flex: 3,
          hideable: false,
          sortKey: (b) => b.shortId,
          sortsAsWritten: true,
          cell: (_, b) => Text(_board(l10n, b), key: ValueKey('device-board-row-${b.shortId}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'till',
          label: l10n.devicePairingTillPick,
          rank: 1,
          flex: 2,
          sortKey: (b) => b.tillName,
          cell: (_, b) => Text(b.tillName, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'purpose',
          label: l10n.devicePairingPurpose,
          rank: 3,
          flex: 2,
          sortKey: (b) => b.purpose.wire,
          cell: (_, b) => Text(_purpose(l10n, b), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'status',
          label: l10n.devicesColStatus,
          kind: RecordColumnKind.state,
          rank: 0,
          flex: 2,
          sortKey: (b) => b.status.name,
          cell: (_, b) => Text(_status(l10n, b), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'contact',
          label: l10n.devicesColContact,
          kind: RecordColumnKind.date,
          rank: 2,
          flex: 2,
          sortKey: (b) => b.lastSeen?.millisecondsSinceEpoch ?? 0,
          cell: (context, b) => Text(_contact(context, b), overflow: TextOverflow.ellipsis),
        ),
      ],
      cardBuilder: (context, b) => ListTile(
        key: ValueKey('device-board-row-${b.shortId}'),
        title: Text(_board(l10n, b)),
        subtitle: Text([b.tillName, _purpose(l10n, b), _status(l10n, b)].join(' · ')),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

String _board(AppLocalizations l10n, TillBoard b) => l10n.devicePairingBoard(b.shortId, b.profile?.model ?? b.shortId);

String _purpose(AppLocalizations l10n, TillBoard b) => switch (b.purpose) {
  TillBoardPurpose.till => l10n.devicePairingTillPick,
  TillBoardPurpose.priceTag => l10n.devicePairingPurposePriceTag,
  TillBoardPurpose.seatDisplay => l10n.devicePairingPurposeSeat,
  TillBoardPurpose.kiosk => l10n.memberKioskLabel,
};

String _status(AppLocalizations l10n, TillBoard b) =>
    b.status == TillBoardStatus.pendingApproval ? l10n.devicePairingStatusPending : l10n.devicePairingStatusPaired;

/// When the server last heard from it, at the business's clock (#4688); never a claim that it is online.
String _contact(BuildContext context, TillBoard b) => switch (b.lastSeen) {
  final DateTime at => businessClockFormatOf(context).datesAndTime(DateShape.date, at),
  null => context.l10n.devicePairingNoContact,
};
