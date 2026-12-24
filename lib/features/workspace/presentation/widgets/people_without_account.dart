// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whom a message of the open business does not reach: the people kept without an account. Said, with their number, to
// whoever manages the members, with the two ways to reach them: an invitation, or an e-mail from the person's own mail
// program.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/link_launcher.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../application/addresses_on_file.dart';
import '../../domain/invite_uri.dart';
import '../../domain/member.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/workspace_providers.dart';
import 'invite_sheet.dart';

/// The active people of the open business who have no account, for whoever manages the members; nobody for everybody
/// else, and while the members are not read. A customer an order made for one sale is not invited, so not counted.
final peopleToInviteProvider = Provider.autoDispose<List<Member>>((ref) {
  if (!ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageMembers)) return const [];
  return switch (ref.watch(workspaceMembersProvider)) {
    AsyncValue(:final value?) => [
      for (final m in value)
        if (m.isManaged && !m.isKiosk && !m.oneTime && m.status == MemberStatus.active) m,
    ],
    _ => const [],
  };
});

/// A mail to nobody openly and to [addresses] as blind copies, so that none of them reads the others.
Uri _blindCopyMail(Iterable<String> addresses) =>
    Uri(scheme: 'mailto', query: 'bcc=${addresses.map(Uri.encodeComponent).join(',')}');

/// "4 people have no account and get no messages here.", with the ways to reach them; nothing where nobody is without
/// one, or for a reader who does not manage the members.
class PeopleWithoutAccountLine extends ConsumerStatefulWidget {
  const PeopleWithoutAccountLine({super.key});

  /// From this width on the buttons stand beside the line; below it they stand under it.
  // content-fit: the sentence and both buttons stand on one line from here in the longest of the languages
  static const double besideFrom = 600;

  @override
  ConsumerState<PeopleWithoutAccountLine> createState() => _PeopleWithoutAccountLineState();
}

class _PeopleWithoutAccountLineState extends ConsumerState<PeopleWithoutAccountLine> {
  bool _busy = false;

  /// Opens the person's own mail program with the addresses of [people]. Each address is asked for only now: reading it
  /// is an access the person can see later.
  Future<void> _write(List<Member> people) async {
    final l10n = context.l10n;
    final launch = ref.read(linkLauncherProvider);
    var addresses = const <String>{};
    setState(() => _busy = true);
    final read = await runGuarded(
      context,
      domain: 'members',
      message: 'addresses of people without an account could not be read',
      errorText: l10n.readStateFailed,
      action: () async => addresses = await addressesOnFile(ref, people),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!read) return;
    if (addresses.isEmpty) return AppSnack.info(context, l10n.withoutAccountNoAddress);
    await launch(_blindCopyMail(addresses));
  }

  /// Opens the list of [people], from which each is invited.
  void _invite() => showTask<void>(context, size: TaskSize.short, builder: (_) => const PeopleToInviteList());

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(peopleToInviteProvider);
    if (people.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final line = Text(l10n.withoutAccountLine(people.length), key: const ValueKey('without-account-line'));
    final buttons = Wrap(
      spacing: AppSpacing.sm,
      children: [
        TextButton(
          key: const ValueKey('without-account-invite'),
          onPressed: _invite,
          child: Text(l10n.withoutAccountInvite),
        ),
        TextButton(
          key: const ValueKey('without-account-mail'),
          // a film shows invented people: their real addresses never reach a mail program then
          onPressed: _busy || ref.watch(recordingPrivacyProvider) ? null : () => _write(people),
          child: Text(l10n.withoutAccountMail),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: LayoutBuilder(
        // content-fit: beside the line where it has room, not by the window: the messenger's list is narrow at the desk too
        builder: (context, space) => space.maxWidth >= PeopleWithoutAccountLine.besideFrom
            ? Row(children: [Expanded(child: line), buttons])
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [line, buttons]),
      ),
    );
  }
}

/// The people without an account, by name; a tap opens the invitation that hands the person their profile.
@visibleForTesting
class PeopleToInviteList extends ConsumerWidget {
  const PeopleToInviteList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final names =
        ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
        const <String, String>{}; // empty-ok: said to be hidden until read
    final people = ref.watch(peopleToInviteProvider);
    return SafeArea(
      child: ListView(
        key: const ValueKey('without-account-list'),
        shrinkWrap: true,
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(l10n.withoutAccountLine(people.length), style: Theme.of(context).textTheme.titleMedium),
          for (final m in people)
            ListTile(
              key: ValueKey('without-account-${m.id}'),
              leading: const Icon(Icons.person_add_alt_outlined),
              title: Text(switch (names[m.id]?.trim() ?? '') {
                '' => l10n.portalPersonHidden,
                final name => name,
              }),
              onTap: workspace == null
                  ? null
                  : () => showInviteSheet(
                      context,
                      workspace: workspace,
                      role: InviteRole.user,
                      memberId: m.id,
                      identity: m.managedIdentity,
                    ),
            ),
        ],
      ),
    );
  }
}
