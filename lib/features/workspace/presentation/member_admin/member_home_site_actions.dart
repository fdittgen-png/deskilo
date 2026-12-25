// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #945, #974 — which site a member calls home: the address their documents
// carry, picked by an admin for a member or by the person for themselves. The
// default site is stored as none.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/settings_dialog.dart';
import '../../domain/member.dart';
import '../../domain/site.dart';
import '../../providers/member_admin_providers.dart';
import '../../providers/workspace_providers.dart';
import 'member_command.dart';

/// #945 — which site a member calls home: the address their documents
/// carry. Null is the workspace's default site.
Future<void> pickMemberHomeSite(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  final sites = await ref.read(sitesProvider.future);
  if (!context.mounted) return;
  await _pickHomeSiteAmong(context, ref, member, sites);
  ref.invalidate(workspaceMembersProvider);
}

/// #974 — the person's OWN home site, from the profiles list: the same
/// dialog over the sites of THAT workspace, the membership list
/// refreshed afterwards (set_member_home_site admits the member since
/// 0178).
Future<void> pickOwnHomeSite(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  final sites = await ref.read(sitesOfProvider(member.workspaceId).future);
  if (!context.mounted) return;
  await _pickHomeSiteAmong(context, ref, member, sites);
  ref
    ..invalidate(myMembershipsProvider)
    ..invalidate(myMemberProvider);
}

/// The dialog and the write, over a given list of sites.
Future<void> _pickHomeSiteAmong(
  BuildContext context,
  WidgetRef ref,
  Member member,
  List<Site> sites,
) async {
  final l10n = context.l10n;
  final chosen = await showSettingsDialog<String>(
    context,
    builder: (context) => SettingsDialog.choice(
      title: l10n.memberHomeSiteLabel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final site in sites)
            ListTile(
              key: ValueKey('home-site-${site.id}'),
              leading: Icon(
                (member.homeSiteId ?? '') == (site.isDefault ? '' : site.id)
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              title: Text(site.name),
              subtitle: site.hasAddress ? Text(site.postalBlock) : null,
              onTap: () =>
                  Navigator.of(context).pop(site.isDefault ? '' : site.id),
            ),
        ],
      ),
    ),
  );
  if (chosen == null || !context.mounted) return;
  await runMemberCommand(
    context,
    message: 'home site change failed',
    action: () =>
        ref.read(memberAdminCommandsProvider).setHomeSite(member, chosen),
  );
}
