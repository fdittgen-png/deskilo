// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/reference_when.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../workspace/domain/member_note_refs.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/presentation/reference_locale.dart';
import '../../../workspace/presentation/widgets/open_conversation.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/reservation.dart';

/// #622 — "message the reserver": when ANOTHER member's reservation
/// blocks a check-in or booking (scan sheet, Plan tab), the surface
/// offers opening THE conversation thread with that member, the
/// composer pre-seeded with the blocking reservation's `[res:…]`
/// reference. One helper, every surface — the kiosk deliberately only
/// NAMES the holder (a wall device cannot write as the member).
///
/// Gated on the messaging feature's own flag ([canMessageReserver],
/// memberNotifications) — no flag of its own. A holder without an account
/// reads no messages, so none is offered.
bool canMessageReserver(WidgetRef ref, Reservation blocking) =>
    ref
        .read(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.memberNotifications) &&
    blocking.memberId != ref.read(myMemberProvider).value?.id &&
    !ref.read(membersWithoutAccountProvider).contains(blocking.memberId);

/// The reference label a seeded message carries: who · space · when —
/// the composer's own reservation-label idiom.
String _blockingLabel(
  Reservation blocking, {
  required String name,
  required String spaceName,
  String? localeName,
}) {
  // Baked into the message for every participant: the reference language's
  // convention, not the sender's clock (see `referenceWhen`).
  final when = referenceWhen(blocking.startsAt, localeName);
  return [name, spaceName, when].where((p) => p.isNotEmpty).join(' · ');
}

/// Opens the conversation with [blocking]'s holder, the composer
/// seeded with the reservation reference.
Future<void> messageReserver(
  BuildContext context,
  WidgetRef ref, {
  required Reservation blocking,
  required String name,
  required String spaceName,
}) async {
  // #1179 — the label is BAKED INTO the message and never re-rendered
  // (see member_note_refs.dart: that is what lets a since-deleted target
  // still read as text). So the language it is baked in must not be the
  // sender's phone: an English reader was shown "31 août" because the
  // sender happened to have a French device. The WORKSPACE's language is
  // the one thing every participant shares — the same rule invitations
  // already follow — and it falls back to the sender's when a space has
  // not set one.
  final localeName = referenceLocale(ref, context);
  // the message is stored: it names the true holder, or nobody, whatever the page shows
  final holder = ref.read(recordingPrivacyProvider)
      ? (await ref.read(memberNamesAsSentProvider))[blocking.memberId] ?? ''
      : name;
  if (!context.mounted) return;
  final token = reservationToken(
    blocking.id,
    _blockingLabel(
      blocking,
      name: holder,
      spaceName: spaceName,
      localeName: localeName,
    ),
  );
  return openDirectConversation(
    context,
    ref,
    memberId: blocking.memberId,
    seedBody: '$token ',
  );
}

/// The shared "Message …" affordance (button form) — scan/space
/// sheets embed it under their blocked-space info.
class MessageReserverButton extends ConsumerWidget {
  const MessageReserverButton({
    super.key,
    required this.blocking,
    required this.name,
    required this.spaceName,
    this.widgetKey,
  });

  final Reservation blocking;
  final String name;
  final String spaceName;
  final Key? widgetKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return OutlinedButton.icon(
      key: widgetKey,
      icon: const Icon(Icons.chat_outlined),
      label: Text(l10n.spaceMessageReserver(name)),
      onPressed: () => messageReserver(
        context,
        ref,
        blocking: blocking,
        name: name,
        spaceName: spaceName,
      ),
    );
  }
}

/// A space held by someone else: the sheet's title and line, the booking
/// that holds it, its holder's name and the space's name.
typedef BlockedSpace = ({
  String title,
  String infoLine,
  Reservation blocking,
  String name,
  String spaceName,
});

/// Regular-member sheet on a seat/space held by someone else (Plan tab,
/// #622): who holds it and until when — plus the message affordance where
/// [offerMessage] (the caller gates on [canMessageReserver]) and, #5231, the
/// free part of the window where [freeLabel] names it. True when the member
/// chose that free part; the caller then opens its booking sheet.
Future<bool> showBlockedSpaceSheet(
  BuildContext context,
  WidgetRef ref,
  BlockedSpace space, {
  bool offerMessage = true,
  String? freeLabel,
}) async {
  final (:title, :infoLine, :blocking, :name, :spaceName) = space;
  final l10n = context.l10n;
  final pick = await showAppSheet<_BlockedPick>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(title.isEmpty ? infoLine : title),
            subtitle: title.isEmpty ? null : Text(infoLine),
          ),
          if (freeLabel != null)
            ListTile(
              key: const ValueKey('blocked-reserve-free'),
              leading: const Icon(Icons.event_available_outlined),
              title: Text(freeLabel),
              onTap: () => Navigator.of(sheetContext).pop(_BlockedPick.free),
            ),
          if (offerMessage)
            ListTile(
              key: const ValueKey('blocked-message-reserver'),
              leading: const Icon(Icons.chat_outlined),
              title: Text(l10n.spaceMessageReserver(name)),
              onTap: () => Navigator.of(sheetContext).pop(_BlockedPick.message),
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    ),
  );
  if (pick == _BlockedPick.free) return true;
  if (pick != _BlockedPick.message || !context.mounted) return false;
  await messageReserver(
    context,
    ref,
    blocking: blocking,
    name: name,
    spaceName: spaceName,
  );
  return false;
}

enum _BlockedPick { free, message }
