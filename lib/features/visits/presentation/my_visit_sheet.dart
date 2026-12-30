// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One guest visit in its sheet: when, where, where it stands, and that it is a visit and not a membership. While it lies
// ahead it is called off here, after one question. What the server refused is said here too, with the way to ask again.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_peek.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/guest_participation.dart';
import '../providers/visits_providers.dart';

class MyVisitSheet extends ConsumerStatefulWidget {
  const MyVisitSheet({super.key, required this.visit});

  final GuestParticipation visit;

  @override
  ConsumerState<MyVisitSheet> createState() => _MyVisitSheetState();
}

class _MyVisitSheetState extends ConsumerState<MyVisitSheet> {
  bool _busy = false, _refused = false;

  GuestParticipation get _visit => widget.visit;

  String get _when => visitWhen(ref.read(appFormatProvider), _visit, now: ref.read(clockOfProvider(_visit.workspaceId)).now(), dated: true);

  /// Asks the server to call the visit off, and puts the sheet away once it has. Whatever it answered, the list shows what
  /// it holds then.
  Future<void> _cancel() async {
    // the sheet may be gone when the answer comes, the page and the list are not
    final page = AppSnack.pageOf(context), reads = ProviderScope.containerOf(context, listen: false);
    final done = context.l10n.visitCancelDone;
    setState(() {
      _busy = true;
      _refused = false;
    });
    var refused = true;
    try {
      refused = await ref.read(guestVisitActionsProvider).cancel(_visit.id, businessId: _visit.workspaceId) == GuestVisitCancelOutcome.refused;
    } on Object catch (error, st) {
      TraceLogger.instance.warn('visits', 'visit cancel failed', error: error, stackTrace: st);
    }
    reads.invalidate(myGuestVisitsProvider);
    if (!refused && page.mounted) AppSnack.success(page, done);
    if (!mounted) return;
    if (refused) {
      setState(() {
        _busy = false;
        _refused = true;
      });
    } else {
      Navigator.of(context).pop();
    }
  }

  /// Which visit it is, before it is called off.
  Future<void> _ask() async {
    final l10n = context.l10n;
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.visitCancelTitle),
        content: Text('${_visit.workspaceName}\n$_when'),
        actions: [
          TextButton(
            key: const ValueKey('me-visit-cancel-keep'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.myReservationsKeep),
          ),
          FilledButton(
            key: const ValueKey('me-visit-cancel-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.visitCancel),
          ),
        ],
      ),
    );
    if ((agreed ?? false) && mounted) await _cancel();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, standing = visitStanding(_visit.status), site = _visit.siteName ?? '';
    return MeSheet(
      key: const ValueKey('me-visit-sheet'),
      title: _visit.workspaceName,
      face: MeFace.business(_visit.workspaceName, hue: MeTokens.of(context).sourceHueOf(_visit.workspaceId)),
      closeKey: const ValueKey('me-visit-sheet-close'),
      button: _visit.status.cancellable
          ? OutlinedButton(
              key: ValueKey('me-visit-cancel-${_visit.id}'),
              onPressed: _busy ? null : () => unawaited(_ask()),
              child: Text(l10n.visitCancel),
            )
          : null,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: MeSpace.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MeFact(Icons.schedule, _when),
            if (site.isNotEmpty) MeFact(Icons.place_outlined, site),
            MeFact(standing.sign ?? Icons.event_available_outlined, visitStatusWords(l10n, _visit.status)),
            MeFact(Icons.badge_outlined, l10n.visitGuestNote),
            if (_refused)
              MeNotice(
                key: ValueKey('me-visit-failed-${_visit.id}'),
                icon: Icons.error_outline,
                text: l10n.visitCancelFailed,
                action: l10n.commonRetry,
                onAction: () => unawaited(_cancel()),
              ),
          ],
        ),
      ),
    );
  }
}

/// Its day and its hours, with the day it ends on where that is another one, and the year where it is not that of [now].
/// [dated] says the day of the month too, where no column beside it does.
String visitWhen(AppFormat format, GuestParticipation visit, {required DateTime now, bool dated = false}) {
  final starts = format.wall(visit.startsAt), ends = format.wall(visit.endsAt);
  final shape = starts.year != now.year
      ? DateShape.weekdayDate
      : dated
      ? DateShape.weekdayMonthDay
      : DateShape.weekday;
  final day = format.dates(shape).format(starts);
  final until = DateUtils.isSameDay(starts, ends)
      ? format.wallTime(ends)
      : '${format.dates(DateShape.weekdayMonthDay).format(ends)}, ${format.wallTime(ends)}';
  return '$day, ${format.wallTime(starts)} – $until';
}

/// How a visit of this status is drawn among the dates of the person.
MeStanding visitStanding(GuestVisitStatus status) => switch (status) {
  GuestVisitStatus.requested => MeStanding.waiting,
  GuestVisitStatus.confirmed || GuestVisitStatus.unknown => MeStanding.settled,
  GuestVisitStatus.declined || GuestVisitStatus.cancelled || GuestVisitStatus.expired => MeStanding.over,
};

/// One word per status, in the reader's language; an unknown status is
/// shown as the server sent it, never as something it is not.
String visitStatusWords(AppLocalizations l10n, GuestVisitStatus status) =>
    switch (status) {
      GuestVisitStatus.requested => l10n.visitStatusRequested,
      GuestVisitStatus.confirmed => l10n.visitStatusConfirmed,
      GuestVisitStatus.declined => l10n.visitStatusDeclined,
      GuestVisitStatus.cancelled => l10n.visitStatusCancelled,
      GuestVisitStatus.expired => l10n.visitStatusExpired,
      GuestVisitStatus.unknown => '?',
    };
