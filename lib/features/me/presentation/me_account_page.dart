// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Privacy and account: who the person is, who sees it, how the app speaks to them and where their places live, none
// of it any business's to decide. One list, the names of its parts on the line every page of Me is narrowed by; at the desk
// the person as others see them stands beside it, so that a change of "Who sees me" is seen where it is made.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/guide_site.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/me_kit/me_narrow.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_source_chip.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/row_sign.dart';
import '../../auth/providers/sign_out.dart';
import '../../profile/presentation/screens/settings_screen.dart';
import 'blocked_people_card.dart';
import 'known_businesses_list.dart';
import 'linked_visibility_card.dart';
import 'me_functions_card.dart';
import 'me_public_card.dart';
import 'me_who_sees_me.dart';
import 'task_wizard_entry.dart';

/// A part of the page. Its [id] ends the key of its chip, `me-section-<id>`: recorded guides and tests name the chip, so a
/// part keeps its own wherever it stands.
enum _Part {
  profile(0),
  seen(1),
  preferences(2),
  installations(5),
  help(3);

  const _Part(this.id);

  final int id;
}

class MeAccountPage extends ConsumerStatefulWidget {
  const MeAccountPage({super.key});

  @override
  ConsumerState<MeAccountPage> createState() => _MeAccountPageState();
}

class _MeAccountPageState extends ConsumerState<MeAccountPage> {
  final _heads = {for (final part in _Part.values) part: GlobalKey()};
  final _focus = {for (final part in _Part.values) part: FocusNode(skipTraversal: true)};

  /// Where the list of the businesses that know the person stands.
  final _known = GlobalKey();

  /// The part whose things are in sight.
  _Part _at = _Part.profile;

  /// Whether the page is on its way to a part that was asked for by its name.
  bool _going = false;

  @override
  void dispose() {
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _go(_Part part) async {
    final head = _heads[part]!.currentContext;
    if (head == null) return;
    setState(() {
      _at = part;
      _going = true;
    });
    _focus[part]!.requestFocus();
    await Scrollable.ensureVisible(head, duration: MeMotion.standardOf(context), curve: MeMotion.standardCurve);
    _going = false;
  }

  /// Brings the businesses that know the person into sight.
  void _goToKnown() {
    final list = _known.currentContext;
    if (list == null) return;
    unawaited(
      Scrollable.ensureVisible(list, duration: MeMotion.standardOf(context), curve: MeMotion.standardCurve),
    );
  }

  /// Marks the part whose heading was the last to pass the top; the last one where the page has come to its end.
  bool _follow(ScrollUpdateNotification scroll) {
    if (_going || scroll.depth != 0) return false;
    var at = _Part.values.first;
    for (final part in _Part.values) {
      final head = _heads[part]!.currentContext?.findRenderObject();
      if (head == null) continue;
      final top = RenderAbstractViewport.of(head).getOffsetToReveal(head, 0).offset;
      if (top <= scroll.metrics.pixels + MeLayout.headHeight) at = part;
    }
    if (scroll.metrics.extentAfter < 1) at = _Part.values.last;
    if (at != _at) setState(() => _at = at);
    return false;
  }

  String _name(_Part part) {
    final l10n = context.l10n;
    return switch (part) {
      _Part.profile => l10n.uxProfileSection,
      _Part.seen => l10n.visibilityTitle,
      _Part.preferences => l10n.uxPreferencesSection,
      _Part.installations => l10n.meGroupConnections,
      _Part.help => l10n.helpTitle,
    };
  }

  /// What stands under the heading of [part]; [beside] where the person as others see them has a place of its own.
  List<Widget> _things(_Part part, {required bool beside}) {
    final l10n = context.l10n;
    List<Widget> rows(AccountTileGroup group) => accountSettingsTiles(context, ref, only: group);
    return switch (part) {
      _Part.profile => [...rows(AccountTileGroup.profile), ...rows(AccountTileGroup.identity)],
      _Part.seen => [
        MeWhoSeesMe(card: !beside, toKnown: _goToKnown),
        const LinkedVisibilityCard(),
        KnownBusinessesList(key: _known),
        const SizedBox(height: MeSpace.s2),
        const BlockedPeopleCard(),
        _Door(
          entryKey: 'me-privacy',
          sign: Icons.shield_outlined,
          title: l10n.privacyTitle,
          onTap: () => context.push(Routes.mePrivacy),
        ),
      ],
      // #4758 -- what the person's own Me shows is one of their preferences
      _Part.preferences => [...rows(AccountTileGroup.account), const MeFunctionsCard()],
      _Part.installations => [
        _Door(
          entryKey: 'me-servers',
          sign: Icons.dns_outlined,
          title: l10n.portalConnections,
          onTap: () => context.push(Routes.connections),
        ),
        ...rows(AccountTileGroup.installations),
      ],
      _Part.help => [
        _Door(
          entryKey: 'me-help',
          sign: Icons.menu_book_outlined,
          title: l10n.searchKindGuide,
          end: Icons.open_in_new,
          onTap: () => openGuide(ref, context),
        ),
        const TaskWizardEntry(entryKey: 'me-task-wizard', chevron: true),
      ],
    };
  }

  Widget _list({required bool beside}) {
    final danger = MeTokens.of(context).states.danger;
    return NotificationListener<ScrollUpdateNotification>(
      onNotification: _follow,
      child: SingleChildScrollView(
        key: const ValueKey('me-account-list'),
        padding: MePage.listPadding(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final part in _Part.values) ...[
              Focus(key: _heads[part], focusNode: _focus[part], child: MeHeading(_name(part))),
              ..._things(part, beside: beside),
            ],
            const SizedBox(height: MeSpace.s4),
            ListTile(
              key: const ValueKey('me-sign-out'),
              leading: RowSign(Icons.logout, color: danger),
              title: Text(context.l10n.authSignOut, style: TextStyle(color: danger)),
              onTap: () => signOutAndForget(ref),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MePage(
      title: l10n.meUtilityAccount,
      narrowing: [
        MeChipLine(
          label: l10n.meAccountParts,
          chosen: _at.index,
          chips: [
            for (final part in _Part.values)
              MeSourceChip(
                chipKey: ValueKey('me-section-${part.id}'),
                label: _name(part),
                selected: part == _at,
                onSelected: () => unawaited(_go(part)),
              ),
          ],
        ),
      ],
      child: LayoutBuilder(
        builder: (context, room) {
          if (!WindowClass.ofWidth(room.maxWidth).atLeast(WindowClass.expanded)) return _list(beside: false);
          return Row(
            key: const ValueKey('visibility-wide'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 3, child: _list(beside: true)),
              const Expanded(
                flex: 2,
                child: MePanel(
                  child: SingleChildScrollView(padding: EdgeInsets.all(MeSpace.s5), child: MePublicCard()),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A row that leads out of the page.
class _Door extends StatelessWidget {
  const _Door({
    required this.entryKey,
    required this.sign,
    required this.title,
    this.end = Icons.chevron_right,
    required this.onTap,
  });

  /// The key of its line.
  final String entryKey;
  final IconData sign;
  final String title;
  final IconData end;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey(entryKey),
    leading: RowSign(sign),
    title: Text(title),
    trailing: Icon(end),
    onTap: onTap,
  );
}
