// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4006 — inside a house of an organisation, the other houses one tap away:
// the chip's menu, the sidebar's head and the rail (#4795 slice 7: a menu
// anchored to its control at the desk, a sheet on a phone). Only the houses of the
// same organisation the person is a member of are listed; every other
// business is reached from Me, as before.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/country_names.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/ui/kit/choice_menu.dart';
import '../../features/profile/presentation/widgets/personal_avatar.dart';
import '../../features/workspace/domain/organisation.dart';
import '../../features/workspace/domain/workspace.dart';
import '../../features/workspace/presentation/widgets/workspace_avatar.dart';
import '../../features/workspace/providers/organisation_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';
import '../route_classes.dart';

/// The other houses of the organisation [currentId] is a house of, in Me's
/// order, each as one of the person's businesses; none while either is
/// being read, or when [currentId] is in no organisation. A business and
/// its development twin are both in the organisation: only the houses of
/// the environment the person is in are listed, so no house comes twice
/// and the twin of the current one is not another house.
List<Workspace> otherHousesOf(WidgetRef ref, String? currentId) {
  if (currentId == null) return const [];
  final organisations = ref.watch(myOrganisationsProvider).value;
  final spaces = ref.watch(myWorkspacesProvider).value;
  if (organisations == null || spaces == null) return const [];
  final byId = {for (final s in spaces) s.id: s};
  final current = byId[currentId];
  if (current == null) return const [];
  return [
    for (final house in housesInEnvironment(
      Organisation.othersOf(organisations, currentId),
      current,
      byId,
    ))
      ?byId[house.workspaceId],
  ];
}

/// #4129 -- how a house is named wherever houses are listed or announced:
/// `Name — Country · CUR`; the business's name alone while it has neither.
String houseLabel(AppLocalizations l10n, Workspace space) {
  final where = countryAndCurrency(
    l10n,
    countryCode: space.countryCode,
    currencyCode: space.currencyCode,
  );
  return where.isEmpty ? space.name : l10n.titleDashDetail(space.name, where);
}

/// Where the houses are opened from, which names their lines' keys: the
/// keys their tests and the recorder press.
enum HouseMenuKeys {
  /// The phone bar's chip.
  chip,

  /// The sidebar's head.
  sidebar;

  /// The line of the house [id].
  ValueKey<String> line(String id) => switch (this) {
    chip => ValueKey('house-$id'),
    sidebar => ValueKey('drawer-house-$id'),
  };

  /// The way back to Me.
  ValueKey<String> get back => switch (this) {
    chip => const ValueKey('house-sheet-back-to-me'),
    sidebar => const ValueKey('drawer-house-back-to-me'),
  };
}

/// #4795 slice 7 — the houses as one short choice: the current house first,
/// checked, then the other houses, each as `Name — Country · CUR`, then the
/// way back to Me. A menu under [context]'s control at the desk, a sheet on a phone
/// (choice_menu.dart). The house picked, if it is another one; null when
/// the person stays, or goes back to Me ([onBackToMe], or Me's home).
///
/// The lines are keyed as [keys] says.
Future<Workspace?> openHouses(
  BuildContext context, {
  required Workspace? current,
  required List<Workspace> houses,
  HouseMenuKeys keys = HouseMenuKeys.chip,
  VoidCallback? onBackToMe,
}) async {
  final l10n = context.l10n;
  MenuChoice<Workspace> line(Workspace space, {bool checked = false}) =>
      MenuChoice<Workspace>(
        key: keys.line(space.id),
        label: houseLabel(l10n, space),
        value: space,
        leading: WorkspaceAvatar(workspace: space, radius: 12),
        checked: checked,
      );
  final picked = await showChoiceMenu<Workspace>(
    context,
    [
      if (current != null) line(current, checked: true),
      for (final space in houses) line(space),
      MenuChoice<Workspace>(
        key: keys.back,
        label: l10n.spaceBackToMe,
        leading: const PersonalAvatar(),
        dividerBefore: true,
        onChosen:
            onBackToMe ??
            () {
              if (context.mounted) GoRouter.of(context).go(kMeHome);
            },
      ),
    ],
    sheetKey: const ValueKey('house-sheet'),
  );
  return picked == null || picked.id == current?.id ? null : picked;
}
