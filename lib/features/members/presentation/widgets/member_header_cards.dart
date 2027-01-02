// SPDX-License-Identifier: AGPL-3.0-or-later
// #2494 — the identity cards at the top of the member profile: who they are
// and what they are doing now. Split out of member_page (was a part file).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/ui/async_read_body.dart' show ReadFailureBanner;
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../core/ui/kit/skeleton.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../profile/presentation/widgets/member_avatar.dart';
import '../../../reservations/domain/reservation.dart';
import '../../../workspace/domain/member.dart';
import '../../domain/directory_status.dart';
import '../../providers/member_sessions_seam.dart';
import '../last_seen_label.dart';

/// Who they are, at a glance: photo with the presence dot, name, role
/// chips, their own status line, when they were last seen, since when
/// they are a member.
class MemberHeaderCard extends StatelessWidget {
  const MemberHeaderCard({
    super.key,
    required this.member,
    required this.name,
    required this.isSelf,
    required this.avatarPath,
    required this.statusText,
    required this.presence,
    required this.now,
    this.neverSeen = false,
  });

  /// Half the width of the picture; the page's skeleton draws it as large.
  static const double avatarRadius = 32;

  final Member member;
  final String name;
  final bool isSelf;
  final String? avatarPath;
  final String statusText;
  final DirectoryPresence presence;
  final DateTime now;

  /// Whether it is known that this person never signed in. Without a last time and without this, the card says nothing.
  final bool neverSeen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final online = presence.kind == DirectoryPresenceKind.online;
    final chips = <Widget>[
      if (member.isOwner)
        MemberChip(l10n.memberRoleOwner,
            foreground: theme.colorScheme.onPrimary,
            background: theme.colorScheme.primary),
      if (member.isAdmin && !member.isOwner)
        MemberChip(l10n.memberRoleAdmin,
            foreground: theme.colorScheme.primary, outlined: true),
      if (member.coOwner == CoOwnerStatus.active)
        MemberChip(l10n.memberCoOwnerChip,
            foreground: theme.colorScheme.primary, outlined: true),
      if (member.coOwner == CoOwnerStatus.passive)
        MemberChip(l10n.memberCoOwnerPassiveChip,
            foreground: theme.colorScheme.onSurfaceVariant, outlined: true),
      if (member.isKiosk)
        MemberChip(l10n.memberKioskLabel,
            foreground: theme.colorScheme.onSurfaceVariant, outlined: true),
      if (member.isManaged)
        MemberChip(l10n.managedProfileChip,
            foreground: theme.colorScheme.tertiary, outlined: true),
      if (member.status == MemberStatus.pending)
        MemberChip(l10n.memberStatusPending,
            foreground: theme.colorScheme.onError,
            background: theme.colorScheme.error),
      if (member.status == MemberStatus.paused)
        MemberChip(l10n.memberStatusPaused,
            foreground: theme.colorScheme.onSurfaceVariant, outlined: true),
      if (member.status == MemberStatus.exited)
        MemberChip(l10n.memberStatusExited,
            foreground: theme.colorScheme.onSurfaceVariant, outlined: true),
    ];
    final presenceText = online
        ? (l10n.directoryOnline)
        : presence.lastSeenAt == null
            ? (neverSeen ? l10n.memberPageNeverSeen : null)
            : relativeLastSeen(l10n, now, presence.lastSeenAt!);
    final joined = member.joinedAt;
    return Card(
      key: const ValueKey('member-page-header'),
      child: Padding(
        padding: AppSpacing.lgAll,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(clipBehavior: Clip.none, children: [
              MemberAvatar(
                memberId: member.id,
                name: name,
                avatarPath: avatarPath,
                radius: avatarRadius,
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  key: const ValueKey('member-page-presence-dot'),
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: online
                        ? AppStatusColors.successOf(brightness)
                        : theme.colorScheme.outlineVariant,
                    border: Border.all(
                        color: theme.colorScheme.surface, width: 2),
                  ),
                ),
              ),
            ]),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSelf
                        ? (l10n.memberPageYou(name))
                        : name,
                    style: theme.textTheme.titleLarge,
                  ),
                  // #928 — the member number, as the invoice prints it.
                  if (member.memberNumber.isNotEmpty)
                    Text(
                      member.memberNumber,
                      key: const ValueKey('member-page-number'),
                      style: theme.textTheme.bodySmall,
                    ),
                  if (chips.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: chips,
                      ),
                    ),
                  if (statusText.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Text(statusText,
                          key: const ValueKey('member-page-status-text'),
                          style: theme.textTheme.bodyMedium),
                    ),
                  if (presenceText != null) Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Row(children: [
                      Icon(Icons.circle,
                          size: 10,
                          color: online
                              ? AppStatusColors.successOf(brightness)
                              : theme.colorScheme.outline),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        presenceText,
                        key: const ValueKey('member-page-presence'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: online
                              ? AppStatusColors.successOf(brightness)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ]),
                  ),
                  if (joined != null)
                    Text(
                      l10n.memberPageSince(
                              appFormatOf(context).dates(DateShape.date).format(appFormatOf(context).wall(joined))),
                      key: const ValueKey('member-page-since'),
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One line of what a person has coming: a place, a class or an appointment.
typedef _Coming = ({DateTime startsAt, Key key, String label, VoidCallback? open});

/// Where they are right now and what comes next — the live check-in,
/// the current reservation, or the next booking as a full sentence, then
/// the upcoming list, each row opening its booking. Classes and
/// appointments stand among the places, in order of time; "no upcoming"
/// is said only once it is known that there is none of all.
class MemberNowCard extends StatelessWidget {
  const MemberNowCard({
    super.key,
    required this.info,
    required this.upcoming,
    required this.targets,
    required this.waiting,
    required this.sessions,
    required this.onOpen,
    required this.onAll,
  });

  final ReservationInfo? info;
  final List<Reservation> upcoming;
  final Map<String, String> targets;
  /// The bookings a decision is pending on (waitingBookingIdsProvider).
  final Set<String> waiting;

  /// Their coming classes and appointments (memberComingSessionsProvider).
  final ComingSessions sessions;
  final void Function(Reservation reservation) onOpen;

  /// #4069 — opens every booking of the member: the calendar, filtered.
  final VoidCallback onAll;

  /// What is coming, the next one first, without the place they are at [now].
  List<_Coming> _coming(BuildContext context, Reservation? now) {
    final l10n = context.l10n, format = appFormatOf(context);
    return <_Coming>[
      for (final r in upcoming)
        if (r.id != now?.id)
          (
            startsAt: r.startsAt,
            key: ValueKey('member-page-reservation-${r.id}'),
            label: _marked(l10n, _memberBookingLabel(format, r.startsAt, r.spaceNameFrom(targets)), r.id),
            open: () => onOpen(r),
          ),
      for (final s in sessions.read.settled ?? const <ComingSession>[]) // empty-ok: the line above or the banner says it is not read
        (
          startsAt: s.startsAt,
          key: ValueKey('member-page-session-${s.id}'),
          label: _memberBookingLabel(format, s.startsAt, s.service),
          open: switch (s.open) { final open? => () => open(context), null => null },
        ),
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final success = AppStatusColors.successOf(theme.brightness);
    final quiet = theme.colorScheme.onSurfaceVariant;
    final now = switch (info) {
      CheckedInNow(:final reservation) || ReservedNow(:final reservation) => reservation,
      _ => null,
    };
    final coming = _coming(context, now);
    final next = coming.firstOrNull;
    final (IconData icon, Color color, String? line) = switch (info) {
      CheckedInNow(:final reservation) => (
          Icons.event_available,
          success,
          _marked(l10n, l10n.memberPageCheckedIn(
                  reservation.spaceNameFrom(targets),
                  appFormatOf(context).time(reservation.startsAt)), reservation.id),
        ),
      ReservedNow(:final reservation) => (
          Icons.event_seat_outlined,
          theme.colorScheme.primary,
          _marked(l10n, l10n.memberPageReservedNow(
                  reservation.spaceNameFrom(targets),
                  appFormatOf(context).time(reservation.endsAt)), reservation.id),
        ),
      _ when next != null => (Icons.event_outlined, quiet, l10n.memberPageNext(next.label)),
      // until the classes are read nobody knows that nothing is coming
      _ when !sessions.read.isCurrent => (Icons.event_outlined, quiet, null),
      _ => (Icons.event_busy_outlined, quiet, l10n.directoryNoUpcoming),
    };
    final rest = now == null ? coming.skip(1) : coming;
    // #4069 — the next few, then a link to the rest: the money and the
    // actions stay within reach of a member with many bookings.
    final shown = rest.take(KitMetrics.previewRows).toList();
    return Card(
      key: const ValueKey('member-page-now'),
      child: Padding(
        padding: AppSpacing.lgAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.memberPageNowHeading,
                style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            if (line != null)
              InkWell(
                key: const ValueKey('member-page-now-line'),
                borderRadius: AppRadius.mdAll,
                onTap: now == null ? next?.open : () => onOpen(now),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(children: [
                    Icon(icon, size: 20, color: color),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(line,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: color)),
                    ),
                  ]),
                ),
              )
            else if (sessions.read.isLoading)
              const SkeletonLine(),
            for (final entry in shown)
              InkWell(
                key: entry.key,
                borderRadius: AppRadius.mdAll,
                onTap: entry.open,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(children: [
                    Icon(Icons.event_outlined, size: 20, color: quiet),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(entry.label, style: theme.textTheme.bodyMedium),
                    ),
                    if (entry.open != null)
                      Icon(Icons.chevron_right, size: 18, color: quiet),
                  ]),
                ),
              ),
            if (sessions.read case AsyncValue(hasError: true, isLoading: false, :final error?))
              ReadFailureBanner(error: error, onRetry: sessions.retry),
            if (rest.length > shown.length)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const ValueKey('member-page-all-bookings'),
                  onPressed: onAll,
                  child: Text(l10n.memberPageAllBookings(coming.length + (now == null ? 0 : 1))),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// [line], and that the booking [id] waits for a decision when it does.
  String _marked(AppLocalizations l10n, String line, String? id) =>
      waiting.contains(id) ? '$line · ${l10n.eventOutcomePending}' : line;
}

class MemberChip extends StatelessWidget {
  const MemberChip(this.label,
      {super.key,
      required this.foreground,
      this.background,
      this.outlined = false});

  final String label;
  final Color foreground;
  final Color? background;
  final bool outlined;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
        decoration: BoxDecoration(
          color: background,
          border: outlined ? Border.all(color: foreground) : null,
          borderRadius: AppRadius.xlAll,
        ),
        child: Text(label,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: foreground)),
      );
}

/// "Wed 2 · 08:00 · A1" — the directory's house style for a booking, of
/// the place or the service [what].
String _memberBookingLabel(AppFormat format, DateTime startsAt, String what) {
  final local = format.wall(startsAt);
  final day =
      '${format.dates(DateShape.weekday).format(local)} ${format.dates(DateShape.day).format(local)}';
  final when = '$day · ${format.time(startsAt)}';
  return what.isEmpty ? when : '$when · $what';
}
