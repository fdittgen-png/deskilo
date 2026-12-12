// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S4 -- the person's own groups of places, one set of actions for every page that shows them (Me › Places and
// the legacy Home list): a group's shown name, naming a new one (refused when blank or taken, #4810), and the choice
// of group for one place. Everything is kept on this device (SpacePrefs) and survives a restart.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/storage/space_prefs_store.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/account_favorite.dart';
import '../application/personal_spaces_view.dart';
import '../providers/me_providers.dart';
import '../providers/space_prefs_provider.dart';
import 'group_name_dialog.dart';

/// What the group picker returns: one of the groups, or a new one to name.
sealed class _GroupChoice {
  const _GroupChoice();
}

class _ExistingGroup extends _GroupChoice {
  const _ExistingGroup(this.id);
  final String id;
}

class _NewGroup extends _GroupChoice {
  const _NewGroup();
}

/// The group actions of a page that holds [ref].
class MeSpaceGroupActions {
  const MeSpaceGroupActions(this.ref);

  final WidgetRef ref;

  /// The name [id] shows: Favorites and Other in the person's language, an own group by the name they gave it.
  static String nameOf(AppLocalizations l10n, SpacePrefs prefs, String id) =>
      switch (id) {
        SpaceGroup.favoritesGroup => l10n.meGroupFavorites,
        SpaceGroup.otherGroup => l10n.meGroupOther,
        _ =>
          prefs.groups.where((g) => g.id == id).firstOrNull?.name ??
              l10n.meGroupOther,
      };

  /// #4810 -- the name of a group: refused in the dialog when blank or another group's, the fixed ones by the names
  /// they show.
  Future<String?> askName(
    BuildContext context, {
    String initial = '',
    String? exceptId,
  }) {
    final l10n = context.l10n;
    final prefs = ref.read(spacePrefsProvider).value;
    final names = {
      l10n.meGroupFavorites.toLowerCase(),
      l10n.meGroupOther.toLowerCase(),
      for (final g in prefs?.groups ?? const <SpaceGroup>[])
        if (g.id != exceptId) g.name.toLowerCase(),
    };
    return showAppDialog<String>(
      context: context,
      builder: (_) => GroupNameDialog(
        initial: initial,
        taken: (name) => names.contains(name.toLowerCase()),
      ),
    );
  }

  /// A new group of the person's own; [thenMove] goes into it once named.
  Future<void> add(BuildContext context, {String? thenMove}) async {
    final name = await askName(context);
    if (name == null || !context.mounted) return;
    final notifier = ref.read(spacePrefsProvider.notifier);
    final id = await notifier.addGroup(name);
    if (id != null && thenMove != null) {
      await notifier.moveToGroup(thenMove, id);
    }
  }

  /// The heart: kept on the account, or on this device only -- then the person is told why.
  Future<void> setFavorite(
    BuildContext context,
    PersonalSpaceRow row, {
    required bool on,
  }) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final kept = await ref
        .read(accountFavoriteCommandProvider)
        .set(
          on: on,
          deviceKey: row.key,
          mark: row.main.ref.networkId,
          clear: [
            for (final side in row.sides)
              if (side.ref.isFavorite) side.ref.networkId,
          ],
        );
    final message = switch (kept) {
      FavoriteKept.account => null,
      FavoriteKept.deviceRefused => l10n.favoriteKeptOnDeviceRefused,
      FavoriteKept.deviceUnreachable => l10n.favoriteKeptOnDeviceUnreachable,
    };
    if (message != null) {
      messenger?.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// #4921 S4 -- puts [row] in [groupId], the one result of a drag onto a group and of "Move to group…". Favorites
  /// is the heart: going in or out of it sets the heart, so the account and this device agree.
  Future<void> placeIn(
    BuildContext context,
    PersonalSpaceRow row,
    String groupId,
  ) async {
    final prefs = await ref.read(spacePrefsProvider.future);
    if (!context.mounted || personalSpaceGroupOf(row, prefs) == groupId) return;
    final favorite = row.favoriteIn(prefs);
    if (groupId == SpaceGroup.favoritesGroup || favorite) {
      await setFavorite(context, row, on: groupId == SpaceGroup.favoritesGroup);
    }
    if (groupId != SpaceGroup.favoritesGroup) {
      await ref.read(spacePrefsProvider.notifier).moveToGroup(row.key, groupId);
    }
  }

  /// "Move to group…": the groups, the current one marked, or a new one.
  Future<void> pick(BuildContext context, String key) async {
    final l10n = context.l10n;
    // #3749 -- the stored layout, or nothing: a picker built on an empty layout would offer no group and move from
    // the wrong one.
    final SpacePrefs prefs;
    try {
      prefs = await ref.read(spacePrefsProvider.future);
    } on Object catch (e, st) {
      TraceLogger.instance.log(
        TraceLevel.info,
        'me',
        'me_space_group_actions: layout unreadable',
        error: e,
        stackTrace: st,
      );
      return;
    }
    if (!context.mounted) return;
    final current = prefs.groupIdOf(key);
    final picked = await showAppSheet<_GroupChoice>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final id in prefs.groupIds)
              ListTile(
                key: ValueKey('me-group-pick-$id'),
                leading: Icon(
                  id == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                title: Text(nameOf(l10n, prefs, id)),
                onTap: () => Navigator.of(sheet).pop(_ExistingGroup(id)),
              ),
            const Divider(),
            ListTile(
              key: const ValueKey('me-group-pick-new'),
              leading: const Icon(Icons.add),
              title: Text(l10n.meGroupAdd),
              onTap: () => Navigator.of(sheet).pop(const _NewGroup()),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    switch (picked) {
      case _NewGroup():
        await add(context, thenMove: key);
      case _ExistingGroup(:final id):
        await ref.read(spacePrefsProvider.notifier).moveToGroup(key, id);
    }
  }
}
