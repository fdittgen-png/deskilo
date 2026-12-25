// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S1 -- Me's navigation (docs/design/ME_DESIGN_LANGUAGE.md §4, §6). Me is about the person, so the person comes
// first: the dock opens on their own avatar (the accent-gradient ring) and a greeting by their first name, which is also
// the door to their account, their data and help. Below it the five destinations; the selected one sits on a soft pill
// that glides to the next with a little overshoot (zero under reduced motion). From 1200 the dock carries labels, from
// 840 it is a rail; on a phone the same pill rides a floating bar.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_menu.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../profile/presentation/widgets/personal_avatar.dart';
import '../../profile/providers/profile_providers.dart' show myProfileProvider;
import 'me_shell.dart' show MeTab;

/// One entry of the avatar menu: its key, icon, label, whether its page is open and what it does.
typedef MeAvatarEntry = ({String key, IconData icon, String label, bool open, VoidCallback onSelected});

/// The dock: [compact] is the rail of a medium window.
class MeDock extends StatelessWidget {
  const MeDock({
    super.key,
    required this.tabs,
    required this.current,
    required this.avatarSelected,
    required this.unread,
    required this.onOpen,
    required this.menu,
    this.compact = false,
  });

  /// The destinations the person did not hide (#4758), in order.
  final List<MeTab> tabs;

  /// The open destination; null when an avatar-menu page is open.
  final MeTab? current;

  /// Whether an avatar-menu page (the account, my data) is open.
  final bool avatarSelected;
  final int unread;
  final ValueChanged<MeTab> onOpen;
  final List<MeAvatarEntry> menu;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final l10n = context.l10n;
    final itemHeight = compact ? MeLayout.railItemHeight : MeLayout.minTarget;
    final index = current == null ? -1 : tabs.indexOf(current!);
    return Padding(
      padding: const EdgeInsets.all(MeLayout.dockInset),
      child: DecoratedBox(
        key: ValueKey(compact ? 'me-rail' : 'me-sidebar'),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: MeRadius.panelAll,
          boxShadow: MeElevation.e1(t),
          border: t.isDark ? Border.all(color: t.decorativeBorder) : null,
        ),
        child: SizedBox(
          width: compact ? MeLayout.dockCompactWidth : MeLayout.dockWidth,
          child: FocusTraversalGroup(
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? MeSpace.s2 : MeSpace.s3, vertical: MeSpace.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    MeAvatarMenu(entries: menu, selected: avatarSelected, variant: compact ? MeAvatarVariant.ring : MeAvatarVariant.greeting),
                    const SizedBox(height: MeSpace.s6),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Stack(
                          children: [
                            _GlidingPill(
                              top: index < 0 ? 0 : index * (itemHeight + MeSpace.s1),
                              height: itemHeight,
                              visible: index >= 0,
                            ),
                            Column(
                              children: [
                                for (final tab in tabs)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: MeSpace.s1),
                                    child: _DockItem(
                                      itemKey: tab.destinationKey,
                                      icon: tab.icon,
                                      selectedIcon: tab.selectedIcon,
                                      label: compact ? tab.compactLabel(l10n) : tab.destinationLabel(l10n),
                                      height: itemHeight,
                                      selected: tab == current,
                                      unread: tab == MeTab.messages ? unread : 0,
                                      compact: compact,
                                      // recorder-key-exempt: the item keys its own InkWell with tab.destinationKey
                                      onTap: () => onOpen(tab),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The selected destination's pill, gliding from the last one to this one.
class _GlidingPill extends StatelessWidget {
  const _GlidingPill({required this.top, required this.height, required this.visible, this.left = 0, this.width});

  final double top;
  final double left;
  final double? width;
  final double height;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    return AnimatedPositioned(
      duration: MeMotion.standardOf(context),
      curve: MeMotion.playfulCurve,
      top: top,
      left: left,
      width: width,
      right: width == null ? 0 : null,
      height: height,
      child: AnimatedOpacity(
        duration: MeMotion.quickOf(context),
        opacity: visible ? 1 : 0,
        child: DecoratedBox(decoration: BoxDecoration(color: t.accentTint, borderRadius: MeRadius.controlAll)),
      ),
    );
  }
}

/// The destination's glyph, with the unread count on Messages, a little lift on hover and a pop when chosen.
class _Glyph extends StatelessWidget {
  const _Glyph({required this.icon, required this.selectedIcon, required this.selected, required this.unread, required this.lifted});

  final IconData icon;
  final IconData? selectedIcon;
  final bool selected;
  final int unread;
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final sign = Icon(selected ? selectedIcon ?? icon : icon, color: selected ? t.accent : t.secondaryText);
    return AnimatedScale(
      duration: MeMotion.quickOf(context),
      curve: MeMotion.playfulCurve,
      scale: selected || lifted ? MeMotion.liftScale : 1,
      child: unread > 0
          ? Badge.count(count: unread, maxCount: 99, backgroundColor: t.accent, textColor: t.onAccent, child: sign)
          : sign,
    );
  }
}

/// A destination of the dock, or in the drawer an entry of the avatar's menu.
class _DockItem extends StatefulWidget {
  const _DockItem({
    required this.itemKey,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedIcon,
    this.height = MeLayout.minTarget,
    this.unread = 0,
    this.compact = false,
  });

  final String itemKey;
  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  final double height;
  final bool selected;
  final int unread;
  final bool compact;
  final VoidCallback onTap;

  @override
  State<_DockItem> createState() => _DockItemState();
}

class _DockItemState extends State<_DockItem> {
  bool _lifted = false;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final selected = widget.selected;
    final text = Theme.of(context).textTheme;
    final label = Text(
      widget.label,
      style: switch ((widget.compact ? text.labelSmall : text.labelMedium)?.copyWith(color: selected ? t.accent : t.text)) {
        final s? => selected ? s.meSelected : s.meResting,
        null => null,
      },
      textAlign: widget.compact ? TextAlign.center : TextAlign.start,
      overflow: TextOverflow.ellipsis,
      maxLines: 1,
    );
    final glyph = _Glyph(icon: widget.icon, selectedIcon: widget.selectedIcon, selected: selected, unread: widget.unread, lifted: _lifted);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        key: ValueKey(widget.itemKey),
        borderRadius: MeRadius.controlAll,
        hoverColor: t.subtle,
        onTap: widget.onTap,
        onHover: (h) => setState(() => _lifted = h),
        onFocusChange: (f) => setState(() => _lifted = f),
        // as wide as the rail, not as its word: a short one would be no target for a finger
        child: SizedBox(
          width: double.infinity,
          height: widget.height,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.compact ? MeSpace.s1 : MeSpace.s3),
            child: widget.compact
                ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [glyph, const SizedBox(height: MeSpace.s1), label])
                : Row(children: [glyph, const SizedBox(width: MeSpace.s3), Expanded(child: label)]),
          ),
        ),
      ),
    );
  }
}

/// The dock of a phone window with a menu: it slides in over the page, and what the avatar's menu holds stands in it too.
class MeDrawer extends StatelessWidget {
  const MeDrawer({
    super.key,
    required this.tabs,
    required this.current,
    required this.unread,
    required this.onOpen,
    required this.menu,
  });

  final List<MeTab> tabs;

  /// The open destination; null when an avatar-menu page is open.
  final MeTab? current;
  final int unread;
  final ValueChanged<MeTab> onOpen;
  final List<MeAvatarEntry> menu;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final l10n = context.l10n;
    Widget item(Widget child) => Padding(padding: const EdgeInsets.only(bottom: MeSpace.s1), child: child);
    return Drawer(
      shape: const RoundedRectangleBorder(borderRadius: MeRadius.panelAll),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: MeSpace.s3, vertical: MeSpace.s4),
          children: [
            const Padding(padding: EdgeInsets.all(MeSpace.s2), child: _Person(greet: true)),
            const SizedBox(height: MeSpace.s6),
            for (final tab in tabs)
              item(DecoratedBox(
                decoration: BoxDecoration(color: tab == current ? t.accentTint : null, borderRadius: MeRadius.controlAll),
                child: _DockItem(
                  itemKey: tab.destinationKey,
                  icon: tab.icon,
                  selectedIcon: tab.selectedIcon,
                  label: tab.destinationLabel(l10n),
                  selected: tab == current,
                  unread: tab == MeTab.messages ? unread : 0,
                  // recorder-key-exempt: the item keys its own InkWell with tab.destinationKey
                  onTap: () => onOpen(tab),
                ),
              )),
            const SizedBox(height: MeSpace.s6),
            for (final e in menu)
              item(DecoratedBox(
                decoration: BoxDecoration(color: e.open ? t.accentTint : null, borderRadius: MeRadius.controlAll),
                child: _DockItem(itemKey: e.key, icon: e.icon, label: e.label, selected: e.open, onTap: e.onSelected),
              )),
          ],
        ),
      ),
    );
  }
}

/// The phone's navigation: a floating bar over the canvas, the same gliding pill under the open destination.
class MeBar extends StatelessWidget {
  const MeBar({super.key, required this.tabs, required this.selectedIndex, required this.unread, required this.onOpen});

  final List<MeTab> tabs;

  /// The open destination's place in [tabs]; null on an avatar-menu page.
  final int? selectedIndex;
  final int unread;
  final ValueChanged<MeTab> onOpen;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    // #4921 -- the bar grows with the person's text size: a label set larger never runs out of its slot.
    final label = text.labelSmall;
    final size = label?.fontSize ?? 0;
    final grown = (MediaQuery.textScalerOf(context).scale(size) - size) * (label?.height ?? 1);
    final height = MeLayout.barItemHeight + (grown > 0 ? grown : 0);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(MeSpace.s3, 0, MeSpace.s3, MeSpace.s3),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: MeRadius.panelAll,
            boxShadow: MeElevation.e2(t),
            border: t.isDark ? Border.all(color: t.decorativeBorder) : null,
          ),
          child: Padding(
            padding: const EdgeInsets.all(MeSpace.s1),
            child: LayoutBuilder(builder: (context, box) {
              final width = box.maxWidth / tabs.length;
              final at = selectedIndex;
              return SizedBox(
                height: height,
                child: Stack(children: [
                  _GlidingPill(
                    top: 0,
                    left: (at ?? 0) * width,
                    width: width,
                    height: height,
                    visible: at != null,
                  ),
                  Row(children: [
                    for (final (i, tab) in tabs.indexed)
                      SizedBox(
                        width: width,
                        child: Semantics(
                          selected: i == at,
                          button: true,
                          child: InkWell(
                            key: ValueKey(tab.destinationKey),
                            borderRadius: MeRadius.controlAll,
                            onTap: () => onOpen(tab),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              _Glyph(
                                icon: tab.icon,
                                selectedIcon: tab.selectedIcon,
                                selected: i == at,
                                unread: tab == MeTab.messages ? unread : 0,
                                lifted: false,
                              ),
                              const SizedBox(height: MeSpace.s1),
                              // a word larger than its fifth of the bar is drawn smaller, never cut
                              FittedBox(fit: BoxFit.scaleDown, child: Text(
                                tab.compactLabel(l10n),
                                style: switch (text.labelSmall?.copyWith(color: i == at ? t.accent : t.secondaryText)) {
                                  final s? => i == at ? s.meSelected : s.meResting,
                                  null => null,
                                },
                                maxLines: 1,
                              )),
                            ]),
                          ),
                        ),
                      ),
                  ]),
                ]),
              );
            }),
          ),
        ),
      ),
    );
  }
}

/// How the person's avatar shows: the ring alone (the phone's header, the rail) or with the greeting (the dock's head).
enum MeAvatarVariant { ring, greeting }

/// The person: their avatar in the accent-gradient ring, and with [greet] their first name beside it.
class _Person extends ConsumerWidget {
  const _Person({required this.greet});

  final bool greet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = MeTokens.of(context);
    final l10n = context.l10n;
    final ring = DecoratedBox(
      decoration: BoxDecoration(gradient: t.gradient, shape: BoxShape.circle),
      child: Padding(
        padding: const EdgeInsets.all(MeSpace.hair),
        child: DecoratedBox(
          decoration: BoxDecoration(color: t.surface, shape: BoxShape.circle),
          child: Padding(
            padding: const EdgeInsets.all(MeSpace.hair),
            child: PersonalAvatar(radius: greet ? MeLayout.avatarRadiusLarge : MeLayout.avatarRadius),
          ),
        ),
      ),
    );
    if (!greet) return Center(child: ring);
    final first = (ref.watch(myProfileProvider).value?.displayName ?? '').trim().split(RegExp(r'\s+')).first;
    final text = Theme.of(context).textTheme;
    final chip = DecoratedBox(
      key: const ValueKey('me-scope-badge'),
      decoration: BoxDecoration(color: t.accentTint, borderRadius: MeRadius.pillAll),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2, vertical: MeSpace.hair),
        child: Text(
          l10n.meContextPersonal,
          style: text.labelSmall?.copyWith(color: t.accent).meSelected,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
    return Row(children: [
      ring,
      const SizedBox(width: MeSpace.s3),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(
            first.isEmpty ? l10n.meDockHelloNoName : l10n.meDockHello(first),
            style: text.titleMedium?.copyWith(color: t.text).meDisplay,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: MeSpace.s1),
          chip,
        ]),
      ),
    ]);
  }
}

/// The person, first: their avatar, and on the dock a greeting by their first name. It opens the avatar menu (the
/// account, my data, help).
class MeAvatarMenu extends StatelessWidget {
  const MeAvatarMenu({super.key, required this.entries, this.selected = false, this.variant = MeAvatarVariant.ring});

  final List<MeAvatarEntry> entries;

  /// Whether an avatar-menu page is open: the avatar is then the selected item.
  final bool selected;
  final MeAvatarVariant variant;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final greet = variant == MeAvatarVariant.greeting;
    return MeMenu<MeAvatarEntry>(
      entries: [
        for (final e in entries) MeMenuEntry(key: ValueKey(e.key), value: e, icon: e.icon, child: Text(e.label)),
      ],
      // recorder-key-exempt: each entry of the menu carries the key it was handed
      onSelected: (entry) => entry.onSelected(),
      button: (context, act) => Semantics(
        button: true,
        selected: selected,
        label: context.l10n.meAvatarMenu,
        excludeSemantics: true,
        child: InkWell(
          key: const ValueKey('me-profile-settings'),
          borderRadius: MeRadius.cardAll,
          hoverColor: t.subtle,
          onTap: act,
          child: AnimatedContainer(
            duration: MeMotion.quickOf(context),
            constraints: const BoxConstraints(minHeight: MeLayout.minTarget, minWidth: MeLayout.minTarget),
            padding: EdgeInsets.all(greet ? MeSpace.s2 : MeSpace.s1),
            decoration: BoxDecoration(
              color: selected ? t.accentTint : meClear(t.accentTint),
              borderRadius: MeRadius.cardAll,
            ),
            child: _Person(greet: greet),
          ),
        ),
      ),
    );
  }
}
