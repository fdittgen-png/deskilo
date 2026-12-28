// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/row_sign.dart';
import '../../directory/providers/messenger_providers.dart';
import '../../directory/providers/whatsapp_handover_providers.dart';

/// One line under "Who sees what": with how many people the own WhatsApp number is shared one by one, on every installation
/// of the person. Its sheet names them, each with the way to take the number back. Nothing while it is shared with nobody;
/// an installation that does not answer is said to be one.
class WhatsappSharesTile extends ConsumerWidget {
  const WhatsappSharesTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(whatsappSharesEverywhereProvider);
    final count = all.shares.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (count > 0)
          ListTile(
            key: const ValueKey('me-whatsapp-shares'),
            leading: const RowSign(Icons.contact_phone_outlined),
            title: Text(context.l10n.whatsappSharedWith(count)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => unawaited(showAppSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => const WhatsappSharesSheet(),
            )),
          ),
        for (final failure in all.unread) _SharesUnread(failure),
      ],
    );
  }
}

/// Says of an installation that nobody can say now with whom the number is shared there, with the way to try again.
class _SharesUnread extends ConsumerWidget {
  const _SharesUnread(this.unread);

  final WhatsappSharesUnread unread;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ReadFailureBanner(
        key: ValueKey('me-whatsapp-shares-unavailable${unread.at.host.isEmpty ? '' : '-${unread.at.host}'}'),
        error: unread.error,
        refusal: unread.at.host.isEmpty ? null : context.l10n.whatsappSharesUnread(unread.at.host),
        onRetry: () => readWhatsappAgain(ref),
      );
}

/// The people the own WhatsApp number is shared with, each with "Take back"; of another installation with its host.
@visibleForTesting
class WhatsappSharesSheet extends ConsumerStatefulWidget {
  const WhatsappSharesSheet({super.key});

  @override
  ConsumerState<WhatsappSharesSheet> createState() => _WhatsappSharesSheetState();
}

class _WhatsappSharesSheetState extends ConsumerState<WhatsappSharesSheet> {
  /// The people whose "Take back" is running: a second tap does nothing.
  final _ending = <String>{};

  /// One share by its person and, away from the installation of the person, by its installation.
  static String _keyOf(WhatsappShareAt entry) =>
      [entry.share.userId, if (entry.at.host.isNotEmpty) entry.at.host].join('-');

  /// Takes the number back from the person of [entry], on the installation that holds the share, and reads the list again.
  Future<void> _end(WhatsappShareAt entry) async {
    final (:at, :share) = entry;
    if (!_ending.add(_keyOf(entry))) return;
    setState(() {});
    try {
      final ok = await runGuarded(
        context,
        domain: 'me',
        message: 'take a whatsapp number back failed',
        errorText: context.l10n.portalActionFailed,
        action: () => ref.read(messengerActionsProvider(source: at.source)).endWhatsappShare(share.userId),
      );
      if (ok && mounted) {
        // An open conversation says that the number is shared, so it is asked again as well.
        readWhatsappAgain(ref);
        await ref.read(whatsappSharesProvider(at.source).future);
      }
    } finally {
      _ending.remove(_keyOf(entry));
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final all = ref.watch(whatsappSharesEverywhereProvider);
    return MeSheet(
      key: const ValueKey('me-whatsapp-shares-sheet'),
      title: l10n.whatsappSharedWith(all.shares.length),
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final entry in all.shares)
            ListTile(
              key: ValueKey('whatsapp-share-${_keyOf(entry)}'),
              leading: MeFace.person(entry.share.name),
              title: Text(entry.share.name.isEmpty ? l10n.blockedUnnamed : entry.share.name),
              subtitle: entry.at.host.isEmpty ? null : Text(entry.at.host),
              trailing: TextButton(
                key: ValueKey('whatsapp-share-end-${_keyOf(entry)}'),
                onPressed: _ending.contains(_keyOf(entry)) ? null : () => unawaited(_end(entry)),
                child: Text(l10n.whatsappTakeBack),
              ),
            ),
          for (final failure in all.unread) _SharesUnread(failure),
        ],
      ),
    );
  }
}
