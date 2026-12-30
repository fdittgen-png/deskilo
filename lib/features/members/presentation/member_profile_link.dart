// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/page_spec.dart';
import '../../../core/phone/phone_entry.dart';
import '../../../core/settings/directory_windows.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../directory/domain/messenger.dart';
import '../../directory/presentation/messenger/whatsapp_handover_sheet.dart';
import '../../plan/providers/floor_plan_providers.dart';
import '../../reservations/domain/reservation.dart';
import '../../reservations/presentation/widgets/reservation_detail_sheet.dart';
import '../../workspace/domain/member.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/directory_card.dart';
import '../domain/directory_status.dart';
import '../providers/directory_providers.dart';
import 'screens/member_page.dart';
import 'widgets/member_profile_sheet.dart';

/// Opens a member's profile from ANYWHERE, resolving what the sheet
/// needs from providers (#695).
///
/// The messaging centre has a member id and nothing else; the directory
/// has already loaded profiles, presence and reservations by the time it
/// draws a row. This bridges the two so both show the same thing —
/// reservations, the live check-in, status, and the contact details the
/// viewer is allowed to see.
Future<void> openMemberProfile(
  BuildContext context,
  WidgetRef ref, {
  required String memberId,
}) async {
  final members = ref.read(workspaceMembersProvider).value ?? const <Member>[];
  final member = members.withCustomers.where((m) => m.id == memberId).firstOrNull;
  if (member == null) return;
  // #825 — one page per person when its flag is on.
  if (ref
      .read(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.memberPage)) {
    await openMemberPage(context, memberId);
    return;
  }
  final names = ref.read(memberNamesProvider).value ?? const {};
  // Switched off in the business, no number is offered here either.
  final whatsappOn = ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.whatsappIntegration);
  final known = ref.read(memberProfilesProvider).value?[member.userId];
  final profile = whatsappOn ? known : known?.copyWith(whatsapp: '');
  final reservations =
      ref.read(directoryReservationsProvider).value ?? const <Reservation>[];
  final now = ref.read(realClockProvider).now();
  if (!context.mounted) return;
  await showMemberProfileSheet(
    context,
    card: DirectoryCard(
      member: member,
      name: names[memberId] ?? '',
      isSelf: ref.read(myMemberProvider).value?.id == memberId,
      profile: profile,
      presence: resolveDirectoryPresence(
        lastSeenAt: profile?.lastSeenAt,
        now: now,
        isSelf: ref.read(myMemberProvider).value?.id == memberId,
        onlineWindow: ref.read(directoryWindowsProvider).onlineWindow,
      ),
      reservationInfo: resolveReservationInfo(
        memberId: memberId,
        reservations: reservations,
        now: now,
        upcomingWindow: ref.read(directoryWindowsProvider).upcomingWindow,
      ),
      // The member's own bookings, upcoming first — the same slice the
      // directory row shows, computed here because the screen's private
      // filter is not reachable and is two lines anyway.
      memberReservations: [
        for (final r in reservations)
          if (r.memberId == memberId && r.endsAt.isAfter(now)) r,
      ]..sort((a, b) => a.startsAt.compareTo(b.startsAt)),
      targetNames: ref.read(targetNamesProvider).value ?? const {},
      now: now,
    ),
    onWhatsapp: () => unawaited(WhatsappChat(profile?.id, names[memberId] ?? '').open(context, ref)),
    // Through the shared helper (#422): opening the sheet directly here
    // discards the popped target, and "Show on plan" then silently does
    // nothing.
    onOpenReservation: (r) => showReservationDetail(context, ref, r),
  );
}

/// #825 — pushes the member page: the route when a router hosts the
/// caller (deep-linkable), a plain page push otherwise.
Future<void> openMemberPage(BuildContext context, String memberId) async {
  await openLocation<void>(
    context,
    '/member/$memberId',
    orBuild: (_) => MemberPage(memberId: memberId),
  );
}

/// *Chat on WhatsApp* with a member met in the directory, on their page or in their short profile: the sheet that shows what
/// goes along, without a quotation, because there is no conversation yet and none is made by this.
class WhatsappChat {
  const WhatsappChat(this.user, this.name);

  /// The account of the member; null for one without an account or whose profile is not shown.
  final String? user;
  final String name;

  /// Asks the server for the number and shows the sheet with it. The list on the screen may be older than the choice of its
  /// owner, so its number is not used; without one to use now the person is told, and no sheet opens.
  Future<void> open(BuildContext context, WidgetRef ref) async {
    final user = this.user;
    if (user == null) return;
    final l10n = context.l10n;
    final business = ref.read(currentWorkspaceProvider).value?.name ?? '';
    final asked = ref.read(realClockProvider).now();
    final now = await _numberNow(ref, user);
    // A second tap while the server was asked: its sheet is open already.
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) return;
    if (now == null || now.state != WhatsappState.ready) {
      return AppSnack.error(context, now == null ? l10n.whatsappHandoverNotAsked : l10n.whatsappHandoverGone);
    }
    await showWhatsappHandoverSheet(
      context,
      entry: parsePhone(now.number),
      who: name,
      along: (
        about: business.isEmpty ? '' : l10n.whatsappHandoverAboutPlace(business),
        subject: null,
        messages: const [],
        link: '',
      ),
      fresh: (ref, _) => _numberNow(ref, user),
      asked: asked,
    );
  }
}

/// The number of [user] as the members of the business see it now; theirsMissing when it is hidden, gone or switched off, and
/// null when nobody can say.
Future<WhatsappHandover?> _numberNow(WidgetRef ref, String user) async {
  try {
    if (!ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.whatsappIntegration)) {
      return const WhatsappHandover(WhatsappState.off);
    }
    final number = (await ref.refresh(memberProfilesProvider.future))[user]?.whatsapp ?? '';
    return WhatsappHandover(number.isEmpty ? WhatsappState.theirsMissing : WhatsappState.ready, number: number);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('members', 'whatsapp number not confirmed', error: e.runtimeType, stackTrace: st);
    return null;
  }
}
