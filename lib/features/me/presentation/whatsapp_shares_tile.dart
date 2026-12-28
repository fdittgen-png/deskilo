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
import '../../directory/domain/messenger.dart';
import '../../directory/providers/messenger_providers.dart';
import '../../directory/providers/whatsapp_handover_providers.dart';

/// One line under "Who sees what": with how many people the own WhatsApp number is shared one by one. Its sheet names them,
/// each with the way to take the number back. Nothing while it is shared with nobody.
class WhatsappSharesTile extends ConsumerWidget {
  const WhatsappSharesTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(whatsappSharesProvider);
    if (!read.hasValue && read.hasError && !read.isLoading) {
      return ReadFailureBanner(
        key: const ValueKey('me-whatsapp-shares-unavailable'),
        error: read.error!,
        onRetry: () => ref.invalidate(whatsappSharesProvider),
      );
    }
    final shares = read.value ?? const [];
    if (shares.isEmpty) return const SizedBox.shrink();
    return ListTile(
      key: const ValueKey('me-whatsapp-shares'),
      leading: const RowSign(Icons.contact_phone_outlined),
      title: Text(context.l10n.whatsappSharedWith(shares.length)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => unawaited(showAppSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const WhatsappSharesSheet(),
      )),
    );
  }
}

/// The people the own WhatsApp number is shared with, each with "Take back".
@visibleForTesting
class WhatsappSharesSheet extends ConsumerStatefulWidget {
  const WhatsappSharesSheet({super.key});

  @override
  ConsumerState<WhatsappSharesSheet> createState() => _WhatsappSharesSheetState();
}

class _WhatsappSharesSheetState extends ConsumerState<WhatsappSharesSheet> {
  /// The people whose "Take back" is running: a second tap does nothing.
  final _ending = <String>{};

  /// Takes the number back from [share]'s person, and reads the list again.
  Future<void> _end(WhatsappShare share) async {
    if (!_ending.add(share.userId)) return;
    setState(() {});
    try {
      final ok = await runGuarded(
        context,
        domain: 'me',
        message: 'take a whatsapp number back failed',
        errorText: context.l10n.portalActionFailed,
        action: () => ref.read(messengerActionsProvider()).endWhatsappShare(share.userId),
      );
      if (ok && mounted) {
        ref
          ..invalidate(whatsappSharesProvider)
          // an open conversation says that the number is shared
          ..invalidate(whatsappHandoverProvider);
        await ref.read(whatsappSharesProvider.future);
      }
    } finally {
      _ending.remove(share.userId);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shares = ref.watch(whatsappSharesProvider).value ?? const [];
    return MeSheet(
      key: const ValueKey('me-whatsapp-shares-sheet'),
      title: l10n.whatsappSharedWith(shares.length),
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final share in shares)
            ListTile(
              key: ValueKey('whatsapp-share-${share.userId}'),
              leading: MeFace.person(share.name),
              title: Text(share.name.isEmpty ? l10n.blockedUnnamed : share.name),
              trailing: TextButton(
                key: ValueKey('whatsapp-share-end-${share.userId}'),
                onPressed: _ending.contains(share.userId) ? null : () => unawaited(_end(share)),
                child: Text(l10n.whatsappTakeBack),
              ),
            ),
        ],
      ),
    );
  }
}
