// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4454 -- the till boards of the business on Settings › Devices: each with its till, its model, its fingerprint and
// whether it waits for approval or is connected. The owner approves a waiting board after comparing the fingerprint
// on its screen, and removes a board; the server decides, and its refusal is said in words.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/devices/connected_boards_provider.dart';
import '../../../../core/devices/device_board.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/till_board_bounds.dart';
import '../../providers/till_layout_providers.dart';
import '../till_layout/till_board_preview.dart';
import 'till_board_cashier.dart';
import 'till_board_purpose.dart';

/// The words for a refusal of a board command, or for a server that did not answer.
String tillBoardFailureText(AppLocalizations l10n, Object error) => switch (error) {
  TillBoardRefused(reason: TillBoardRefusal.notAllowed) => l10n.devicePairingNotOwner,
  TillBoardRefused(reason: TillBoardRefusal.scope) => l10n.devicePairingTillInactive,
  TillBoardRefused(reason: TillBoardRefusal.proof) => l10n.devicePairingWrongFingerprint,
  TillBoardRefused(reason: TillBoardRefusal.used) => l10n.devicePairingNotWaiting,
  TillBoardRefused(reason: TillBoardRefusal.pending) => l10n.devicePairingPendingRefused,
  TillBoardRefused(reason: TillBoardRefusal.item) => l10n.devicePairingItemRefused, // #4472
  TillBoardRefused(reason: TillBoardRefusal.place) => l10n.devicePairingPlaceRefused, // #4473
  _ => l10n.devicePairingFailed,
};

class TillBoardList extends ConsumerWidget {
  const TillBoardList({super.key, required this.workspaceId, required this.boards, required this.owner});

  final String workspaceId;
  final List<TillBoard> boards;

  /// Whether the actions are offered: the server refuses them to anyone else anyway.
  final bool owner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (boards.isEmpty) return Text(l10n.devicePairingNone, key: const ValueKey('device-pairing-none'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final b in boards) ...[
          _BoardCard(workspaceId: workspaceId, board: b, owner: owner),
          const FormGap.small(),
        ],
      ],
    );
  }
}

String _amount(BuildContext context, TillBoardPending p) => appFormatOf(context).exactMinor(p.amountMinor, p.currency);
String _since(BuildContext context, TillBoardPending p) => boardFormatOf(context).datesAndTime(DateShape.monthDay, p.since);

class _BoardCard extends ConsumerWidget {
  const _BoardCard({required this.workspaceId, required this.board, required this.owner});

  final String workspaceId;
  final TillBoard board;
  final bool owner;

  Future<void> _act(BuildContext context, WidgetRef ref, Future<void> Function(TillBoardPort port) command) async {
    final l10n = context.l10n;
    try {
      await command(ref.read(tillBoardPortProvider));
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.info, 'till', 'a till board command refused or failed', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, tillBoardFailureText(l10n, e));
    }
    ref.invalidate(connectedTillBoardsProvider(workspaceId));
  }

  /// #4472, #4473 -- the owner's choice for the board: a seat display's place, or a till's or price tag's purpose.
  Future<void> _savePurpose(WidgetRef ref, TillBoardChoice choice) async {
    final port = ref.read(tillBoardPortProvider);
    if (choice.place case final TillBoardPlace place) {
      await port.setPlace(board.id, place);
    } else {
      await port.setPurpose(board.id, choice.purpose, itemId: choice.itemId);
    }
    ref.invalidate(connectedTillBoardsProvider(workspaceId));
  }

  Future<bool> _confirm(BuildContext context, String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              key: const ValueKey('device-board-cancel'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              key: const ValueKey('device-board-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final waiting = board.status == TillBoardStatus.pendingApproval;
    final model = board.profile?.model ?? board.shortId;
    // #4452 -- its till's published layout past what a board draws: the board keeps its last one, and says so here too
    final published = ref.watch(tillPublishedLayoutProvider((workspaceId: workspaceId, tillId: board.tillId))).value;
    final over = published == null ? null : tillBoardOver(published);
    return Card(
      key: ValueKey('device-connected-${board.shortId}'),
      child: Padding(
        padding: AppSpacing.gutterAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.devicePairingBoard(board.shortId, model), style: theme.textTheme.titleMedium),
            Text(l10n.devicePairingTill(board.tillName)),
            Text(waiting ? l10n.devicePairingStatusPending : l10n.devicePairingStatusPaired),
            // #4472 -- a price tag names its item
            if (tillBoardPurposeLine(context, board) case final String line)
              Text(line, key: ValueKey('device-board-purpose-line-${board.shortId}')),
            Text(l10n.devicePairingFingerprint(board.fingerprint), style: theme.textTheme.bodySmall),
            // #4455 -- the firmware it runs, and when the server last heard from it: a time, never "online"
            if (board.firmware.isNotEmpty) Text(l10n.devicePairingFirmware(board.firmware), style: theme.textTheme.bodySmall),
            Text(
              switch (board.lastSeen) {
                final DateTime at => l10n.devicePairingLastContact(boardFormatOf(context).datesAndTime(DateShape.date, at)),
                null => l10n.devicePairingNoContact,
              },
              key: ValueKey('device-board-contact-${board.shortId}'),
              style: theme.textTheme.bodySmall,
            ),
            // #4455 -- a payment the board keeps and has not settled
            if (board.pending case final TillBoardPending p)
              Text(
                l10n.devicePairingPendingPayment(_amount(context, p), p.shortReceipt, _since(context, p)),
                key: ValueKey('device-board-pending-${board.shortId}'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            if (over != null)
              Text(
                l10n.devicePairingLayoutOver(TillBoardBounds.maxPages, TillBoardBounds.maxKeys),
                key: ValueKey('device-board-layout-over-${board.shortId}'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            // #4517 -- whether it asks for a cashier, and who sells on it until when
            if (board.lease case final TillBoardLease lease)
              Text(boardLeaseText(context, lease), key: ValueKey('device-board-lease-${board.shortId}'))
            else if (board.cashierAsked)
              Text(l10n.boardCashierAsks, key: ValueKey('device-board-asks-${board.shortId}')),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                // #4455 -- what the board draws of its till's layout, for whoever sees the list
                TextButton(
                  key: ValueKey('device-board-preview-${board.shortId}'),
                  onPressed: () => showTillBoardPreview(context, workspaceId: workspaceId, tillId: board.tillId, tillName: board.tillName, profile: board.profile),
                  child: Text(l10n.devicePairingPreview),
                ),
                if (owner) ...[
                  if (!waiting)
                    TextButton(
                      key: ValueKey('device-board-purpose-${board.shortId}'),
                      onPressed: () => showTillBoardPurposeSheet(
                        context,
                        board: board,
                        save: (choice) => _savePurpose(ref, choice),
                      ),
                      child: Text(l10n.devicePairingPurpose),
                    ),
                  TextButton(
                    key: ValueKey('device-board-revoke-${board.shortId}'),
                    onPressed: () async {
                      // #4455 -- a board that keeps a payment stays removable (it may be lost or broken), once its
                      // owner read which payment is left to check at the till
                      final body = switch (board.pending) {
                        final TillBoardPending p => l10n.devicePairingRevokePendingBody(_amount(context, p), p.shortReceipt, _since(context, p)),
                        null => l10n.devicePairingRevokeBody,
                      };
                      if (await _confirm(context, l10n.devicePairingRevoke, body, l10n.devicePairingRevoke) &&
                          context.mounted) {
                        await _act(context, ref, (port) => port.revoke(board.id));
                      }
                    },
                    child: Text(l10n.devicePairingRevoke),
                  ),
                  if (board.lease case final TillBoardLease lease)
                    TextButton(
                      key: ValueKey('device-board-end-${board.shortId}'),
                      onPressed: () => _act(context, ref, (port) => port.endLease(lease.id)),
                      child: Text(l10n.boardCashierEnd),
                    ),
                  if (waiting)
                    FilledButton(
                      key: ValueKey('device-board-approve-${board.shortId}'),
                      onPressed: () async {
                        if (await _confirm(context, l10n.devicePairingApprove, l10n.devicePairingApproveBody(board.fingerprint),
                                l10n.devicePairingApprove) &&
                            context.mounted) {
                          await _act(context, ref, (port) => port.approve(board.id, board.fingerprint));
                        }
                      },
                      child: Text(l10n.devicePairingApprove),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
