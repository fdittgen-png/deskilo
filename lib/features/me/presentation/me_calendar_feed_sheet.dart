// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M2 -- the person's calendar elsewhere: the address another calendar subscribes to. It shows the busy times
// until the person asks for every date in full; it is shown once, when it is made; a new one replaces it, and it can be
// removed. The Demo has no server, so it has no address to copy.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/open_modal.dart';
import '../application/me_calendar_feed_commands.dart';
import '../domain/me_calendar_feed.dart';
import '../providers/me_calendar_providers.dart';

/// Opens the sheet of the person's calendar address.
Future<void> showMeCalendarFeedSheet(BuildContext context) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const MeCalendarFeedSheet(),
    );

@visibleForTesting
class MeCalendarFeedSheet extends ConsumerStatefulWidget {
  const MeCalendarFeedSheet({super.key});

  @override
  ConsumerState<MeCalendarFeedSheet> createState() =>
      _MeCalendarFeedSheetState();
}

class _MeCalendarFeedSheetState extends ConsumerState<MeCalendarFeedSheet> {
  /// What a new address will show, before there is one.
  MeCalendarFeedDetail _choice = MeCalendarFeedDetail.busy;

  /// The address just made: its secret is shown this once.
  MeCalendarFeed? _made;
  bool _busy = false;

  /// #4808 -- what changes who reads the feed, or breaks the calendars subscribed to it, asks first.
  Future<bool> _ask(String title, String body, String confirm) async {
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            key: const ValueKey('me-calendar-feed-ask-cancel'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('me-calendar-feed-ask-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(confirm),
          ),
        ],
      ),
    );
    return agreed ?? false;
  }

  /// The detail chosen; widening an active feed to every detail asks first.
  Future<void> _detail(
    MeCalendarFeed feed,
    MeCalendarFeedDetail detail,
    String busyWord,
  ) async {
    if (!feed.active) return setState(() => _choice = detail);
    final l10n = context.l10n;
    if (detail == MeCalendarFeedDetail.full &&
        !await _ask(
          l10n.meCalendarFeedAskFullTitle,
          l10n.meCalendarFeedAskFullBody,
          l10n.meCalendarFeedAskFullConfirm,
        )) {
      return;
    }
    await _run((c) => c.show(detail, busyWord: busyWord));
  }

  /// A new address: the subscribed calendars stop until they subscribe again, so it asks first.
  Future<void> _renew(String busyWord) async {
    final l10n = context.l10n;
    if (await _ask(
      l10n.meCalendarFeedAskRenewTitle,
      l10n.meCalendarFeedAskRenewBody,
      l10n.meCalendarFeedRotate,
    )) {
      await _run((c) => c.renew(busyWord: busyWord));
    }
  }

  /// Removing the address ends every subscription, so it asks first.
  Future<void> _remove() async {
    final l10n = context.l10n;
    if (await _ask(
      l10n.meCalendarFeedAskRemoveTitle,
      l10n.meCalendarFeedAskRemoveBody,
      l10n.meCalendarFeedRevoke,
    )) {
      await _run((c) => c.remove());
    }
  }

  Future<void> _run(
    Future<MeCalendarFeed> Function(MeCalendarFeedCommands commands) change,
  ) async {
    final l10n = context.l10n;
    final commands = ref.read(meCalendarFeedCommandsProvider);
    setState(() => _busy = true);
    MeCalendarFeed? answer;
    await runGuarded(
      context,
      domain: 'me',
      message: 'calendar address change failed',
      errorText: l10n.commonSaveFailed,
      action: () async => answer = await change(commands),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (answer?.token != null) _made = answer;
      if (answer?.active == false) _made = null;
    });
    ref.invalidate(meCalendarFeedProvider);
  }

  Future<void> _copy(String text) async {
    final copied = context.l10n.meCalendarFeedCopied;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) AppSnack.success(context, copied);
  }

  @override
  Widget build(BuildContext context) {
    final read = ref.watch(meCalendarFeedProvider);
    return AsyncReadBody<MeCalendarFeed>(
      value: read,
      onRetry: () => ref.invalidate(meCalendarFeedProvider),
      data: (feed) => _body(context, feed),
    );
  }

  Widget _body(BuildContext context, MeCalendarFeed feed) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final busyWord = l10n.meCalendarFeedBusyWord;
    final shown = feed.active ? feed.detail : _choice;
    final address = meCalendarFeedUri(
      ref.watch(meCalendarFeedBackendProvider),
      _made?.token,
    );
    final served =
        Uri.tryParse(ref.watch(meCalendarFeedBackendProvider))?.hasAuthority ??
        false;
    return ListView(
      key: const ValueKey('me-calendar-feed'),
      shrinkWrap: true,
      padding: AppSpacing.lgAll,
      children: [
        Text(l10n.meCalendarFeedTitle, style: text.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.meCalendarFeedIntro),
        if (!served) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.meCalendarFeedNoBackend,
            key: const ValueKey('me-calendar-feed-no-backend'),
            style: text.bodySmall,
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        SegmentedButton<MeCalendarFeedDetail>(
          key: const ValueKey('me-calendar-feed-detail'),
          segments: [
            ButtonSegment(
              value: MeCalendarFeedDetail.busy,
              label: Text(l10n.meCalendarFeedShowBusy),
            ),
            ButtonSegment(
              value: MeCalendarFeedDetail.full,
              label: Text(l10n.meCalendarFeedShowFull),
            ),
          ],
          selected: {shown},
          onSelectionChanged: _busy
              ? null
              : (s) => _detail(feed, s.first, busyWord),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          shown == MeCalendarFeedDetail.busy
              ? l10n.meCalendarFeedShowBusyDesc
              : l10n.meCalendarFeedShowFullDesc,
          style: text.bodySmall,
        ),
        // #4829 -- what the other calendar will call the busy times
        if (shown == MeCalendarFeedDetail.busy)
          Text(
            l10n.meCalendarFeedBusyShown(busyWord),
            key: const ValueKey('me-calendar-feed-busy-word'),
            style: text.bodySmall,
          ),
        const SizedBox(height: AppSpacing.lg),
        if (address != null) ...[
          SelectableText(
            meCalendarWebcalUri(address).toString(),
            key: const ValueKey('me-calendar-feed-address'),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.meCalendarFeedOnce, style: text.bodySmall),
          const SizedBox(height: AppSpacing.sm),
          FilledButton.icon(
            key: const ValueKey('me-calendar-feed-copy'),
            icon: const Icon(Icons.copy),
            label: Text(l10n.meCalendarFeedCopy),
            onPressed: () => _copy(meCalendarWebcalUri(address).toString()),
          ),
        ] else if (!feed.active)
          FilledButton(
            key: const ValueKey('me-calendar-feed-make'),
            onPressed: _busy
                ? null
                : () => _run((c) => c.make(_choice, busyWord: busyWord)),
            child: Text(l10n.meCalendarFeedMake),
          ),
        if (feed.active) ...[
          if (address == null)
            Text(
              l10n.meCalendarFeedActive,
              key: const ValueKey('me-calendar-feed-active'),
            ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            key: const ValueKey('me-calendar-feed-rotate'),
            onPressed: _busy
                ? null
                : () => _renew(busyWord),
            child: Text(l10n.meCalendarFeedRotate),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(l10n.meCalendarFeedRotateDesc, style: text.bodySmall),
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            key: const ValueKey('me-calendar-feed-revoke'),
            onPressed: _busy ? null : _remove,
            child: Text(l10n.meCalendarFeedRevoke),
          ),
        ],
      ],
    );
  }
}
