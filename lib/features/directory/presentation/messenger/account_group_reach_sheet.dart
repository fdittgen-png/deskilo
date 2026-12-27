// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../domain/account_group.dart';
import '../../providers/messenger_providers.dart';

final _groupReachProvider =
    FutureProvider.autoDispose.family<GroupReach, String>((ref, id) =>
        ref.watch(messengerActionsProvider()).groupReach(id), name: '_groupReachProvider');

/// Who a message of mine in a group reached (0384): read, with when, and
/// not yet.
Future<void> showGroupReachSheet(
  BuildContext context,
  WidgetRef ref, {
  required String messageId,
}) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _GroupReach(messageId: messageId),
    );

class _GroupReach extends ConsumerWidget {
  const _GroupReach({required this.messageId});
  final String messageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, format = ref.watch(appFormatProvider);
    final reach = ref.watch(_groupReachProvider(messageId));
    return MeSheet(
      title: l10n.messageInfo,
      child: switch (reach) {
        AsyncData(value: final r) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: MeSpace.s4),
          children: [
            MeHeading(l10n.messageReadBy),
            if (r.readers.isEmpty) const _Nobody(),
            for (final p in r.readers)
              MeEntry(
                face: MeFace.person(p.name),
                title: p.name,
                lines: [Text(format.dateTime(p.readAt))],
                corner: const Icon(Icons.done_all, size: MeSpace.s5),
              ),
            MeHeading(l10n.messageNotReadYet),
            if (r.pending.isEmpty) const _Nobody(),
            for (final name in r.pending)
              MeEntry(face: MeFace.person(name), title: name, corner: const Icon(Icons.done, size: MeSpace.s5)),
          ],
        ),
        AsyncError(:final error) => Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: ReadFailureBanner(
            error: error,
            onRetry: () => ref.invalidate(_groupReachProvider(messageId)),
          ),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

class _Nobody extends StatelessWidget {
  const _Nobody();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s2),
    child: Text('—'),
  );
}
