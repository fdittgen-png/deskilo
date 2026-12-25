// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M2 -- the person's calendar elsewhere: the address another calendar subscribes to. It shows the busy times
// until the person asks for every date in full; it is shown once, when it is made; a new one replaces it, and it can be
// removed. The Demo has no server, so it has no address to copy.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/me_kit/me_dial.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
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
    final read = ref.watch(meCalendarFeedProvider), known = read.value;
    return MeSheet(
      key: const ValueKey('me-calendar-feed'),
      title: context.l10n.meCalendarFeedTitle,
      face: const MeFace.sign(Icons.event_repeat_outlined),
      closeKey: const ValueKey('me-calendar-feed-close'),
      reading: _busy,
      button: known == null ? null : _acts(context, known),
      child: AsyncReadBody<MeCalendarFeed>(
        value: read,
        onRetry: () => ref.invalidate(meCalendarFeedProvider),
        data: (feed) => _body(context, feed),
      ),
    );
  }

  /// Where the address just made is subscribed to; null once it is no longer shown.
  String? get _address {
    final uri = meCalendarFeedUri(ref.watch(meCalendarFeedBackendProvider), _made?.token);
    return uri == null ? null : meCalendarWebcalUri(uri).toString();
  }

  Widget _body(BuildContext context, MeCalendarFeed feed) {
    final l10n = context.l10n, t = MeTokens.of(context), text = Theme.of(context).textTheme;
    final quiet = text.bodySmall?.copyWith(color: t.secondaryText);
    final busyWord = l10n.meCalendarFeedBusyWord, shown = feed.active ? feed.detail : _choice, address = _address;
    final served = Uri.tryParse(ref.watch(meCalendarFeedBackendProvider))?.hasAuthority ?? false;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s2, MeSpace.s4, MeSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MeSpace.s2,
        children: [
          Text(l10n.meCalendarFeedIntro),
          if (!served) Text(l10n.meCalendarFeedNoBackend, key: const ValueKey('me-calendar-feed-no-backend'), style: quiet),
          const SizedBox(height: MeSpace.s2),
          MeDial<MeCalendarFeedDetail>(
            id: 'me-calendar-feed-detail',
            options: [
              MeDialOption(MeCalendarFeedDetail.busy, l10n.meCalendarFeedShowBusy, Icons.visibility_off_outlined),
              MeDialOption(MeCalendarFeedDetail.full, l10n.meCalendarFeedShowFull, Icons.visibility_outlined),
            ],
            selected: shown,
            enabled: !_busy,
            // recorder-key-exempt: the dial keys each choice <id>-<value>
            onSelected: (detail) {
              if (detail != shown) unawaited(_detail(feed, detail, busyWord));
            },
          ),
          Text(
            shown == MeCalendarFeedDetail.busy ? l10n.meCalendarFeedShowBusyDesc : l10n.meCalendarFeedShowFullDesc,
            style: quiet,
          ),
          // #4829 -- what the other calendar will call the busy times
          if (shown == MeCalendarFeedDetail.busy)
            Text(
              l10n.meCalendarFeedBusyShown(busyWord),
              key: const ValueKey('me-calendar-feed-busy-word'),
              style: quiet,
            ),
          if (address != null) ...[
            const SizedBox(height: MeSpace.s2),
            DecoratedBox(
              decoration: ShapeDecoration(
                color: t.subtle,
                shape: const RoundedRectangleBorder(borderRadius: MeRadius.controlAll),
              ),
              child: Padding(
                padding: const EdgeInsets.all(MeSpace.s3),
                child: SelectableText(address, key: const ValueKey('me-calendar-feed-address')),
              ),
            ),
            Text(l10n.meCalendarFeedOnce, style: quiet),
          ] else if (feed.active) ...[
            const SizedBox(height: MeSpace.s2),
            Text(l10n.meCalendarFeedActive, key: const ValueKey('me-calendar-feed-active')),
          ],
          if (feed.active) Text(l10n.meCalendarFeedRotateDesc, style: quiet),
        ],
      ),
    );
  }

  Widget _acts(BuildContext context, MeCalendarFeed feed) {
    final l10n = context.l10n, busyWord = l10n.meCalendarFeedBusyWord, address = _address;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MeSpace.s2,
      children: [
        if (address != null)
          FilledButton.icon(
            key: const ValueKey('me-calendar-feed-copy'),
            icon: const Icon(Icons.copy_outlined),
            label: Text(l10n.meCalendarFeedCopy),
            onPressed: () => _copy(address),
          )
        else if (!feed.active)
          FilledButton(
            key: const ValueKey('me-calendar-feed-make'),
            onPressed: _busy ? null : () => _run((c) => c.make(_choice, busyWord: busyWord)),
            child: Text(l10n.meCalendarFeedMake),
          ),
        if (feed.active) ...[
          OutlinedButton(
            key: const ValueKey('me-calendar-feed-rotate'),
            onPressed: _busy ? null : () => _renew(busyWord),
            child: Text(l10n.meCalendarFeedRotate),
          ),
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
