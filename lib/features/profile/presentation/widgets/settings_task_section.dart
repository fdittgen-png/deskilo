// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/motion/motion.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_tab_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/section_in_view.dart';
import 'settings_section_header.dart';

class SettingsTaskSection extends StatelessWidget {
  const SettingsTaskSection({required this.id, required this.title,
    required this.children, this.initiallyExpanded = true, this.controller, this.summary, super.key});
  final String id, title;
  /// #4795 -- a line on the section's current state, on its card at the desk.
  final String? summary;
  final List<Widget> children;
  final bool initiallyExpanded;
  final ExpansibleController? controller;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: AppSpacing.md),
    child: ListTileTheme(
      data: const ListTileThemeData(minTileHeight: 56),
      child: ExpansionTile(key: PageStorageKey('settings-section-$id'),
        controller: controller,
        expansionAnimationStyle: AnimationStyle(duration: motionDuration(context, kThemeAnimationDuration)),
        maintainState: true, initiallyExpanded: initiallyExpanded,
        title: Text(title), children: [
          // #4034 — a closed section's rows stay mounted, not reached by Tab.
          if (controller case final open?) ListenableBuilder(listenable: open,
            builder: (context, _) => ExcludeFocus(excluding: !open.isExpanded,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)))
          else ...children,
        ]),
    ),
  );
}

/// #4844 -- the address word that names the section to bring to the top.
const _sectionParam = 'section';

/// #4844 -- a block of tiles that reads as loose rows under its heading on a
/// phone (Help & about, Sign out) but is one of the section cards at the desk.
class SettingsLooseSection extends StatelessWidget {
  const SettingsLooseSection({required this.id, required this.title, required this.children, super.key});
  final String id, title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [const Divider(), SettingsSectionHeader(title), ...children]);
}

class SettingsTaskPane extends StatefulWidget {
  const SettingsTaskPane({required this.pane, required this.children, super.key});
  final String pane;
  final List<Widget> children;
  @override
  State<SettingsTaskPane> createState() => _SettingsTaskPaneState();
}

class _SettingsTaskPaneState extends State<SettingsTaskPane> {
  final _controllers = <String, ExpansibleController>{};
  final _targets = <String, GlobalKey>{};
  final _focus = <String, FocusNode>{};

  /// The section the reader is in (#3068): marked in the index while
  /// scrolling, and the tapped one while the jump is under way.
  String? _inView;
  bool _jumping = false;
  bool _addressed = false;
  bool _onScroll(ScrollNotification note) {
    if (_jumping) return false;
    final current = sectionInView(note, _targets);
    if (current != null && current != _inView) setState(() => _inView = current);
    return false;
  }
  @override
  void dispose() {
    for (final controller in _controllers.values) { controller.dispose(); }
    for (final node in _focus.values) { node.dispose(); }
    super.dispose();
  }
  Future<void> _jump(String id) async {
    setState(() { _jumping = true; _inView = id; });
    // At the desk the section is a card, always open: it is only brought up.
    if (WindowClass.of(context).index < WindowClass.expanded.index) {
      final duration = motionDuration(context, kThemeAnimationDuration);
      _controllers[id]!.expand();
      _focus[id]!.requestFocus();
      if (duration != Duration.zero) { await Future<void>.delayed(duration); }
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final target = _targets[id]?.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(target,
        duration: motionDuration(context, MotionTokens.standard));
    }
    _jumping = false;
  }
  /// #4844 -- a section named in the address (`?section=`) is brought to the top once.
  void _addressOnce(List<SettingsTaskSection> sections) {
    if (_addressed) return;
    _addressed = true;
    // The router's top page, not this route's state: Settings is also shown
    // in a route pushed beside the router's own pages, which has none.
    final router = GoRouter.maybeOf(context);
    final asked = router == null || router.routerDelegate.currentConfiguration.isEmpty
        ? null : router.state.uri.queryParameters[_sectionParam];
    if (sections.any((s) => s.id == asked)) {
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) unawaited(_jump(asked!)); });
    }
  }

  /// #4795 -- the desk's page: each section a card, in as many columns as the
  /// room holds, with its name, a line on its state and its entries.
  Widget _cards() => SectionedPage(
    id: 'settings-${widget.pane}',
    layout: SectionLayout.cards,
    header: [for (final c in widget.children) if (c is! SettingsTaskSection && c is! SettingsLooseSection) c],
    sections: [for (final c in widget.children) ?switch (c) {
      // The first child is the mark the address scrolls to.
      final SettingsTaskSection s => PageSection(id: s.id, title: s.title,
        description: s.summary?.isEmpty ?? true ? null : s.summary,
        children: [SizedBox.shrink(key: _targets[s.id]), ...s.children]),
      final SettingsLooseSection s => PageSection(id: s.id, title: s.title, children: s.children),
      _ => null,
    }],
  );

  @override
  Widget build(BuildContext context) {
    final sections = widget.children.whereType<SettingsTaskSection>().toList();
    for (final section in sections) {
      _controllers.putIfAbsent(section.id, ExpansibleController.new);
      _targets.putIfAbsent(section.id, GlobalKey.new);
      _focus.putIfAbsent(section.id, () => FocusNode(skipTraversal: true));
    }
    _addressOnce(sections);
    // #4795 -- at the desk every section is a card of the page.
    if (WindowClass.of(context).index >= WindowClass.expanded.index) return _cards();
    return Column(children: [
      // #2313 — the shared section bar: one row, never wrapped.
      SectionJumpBar(
        current: 'settings-link-${_inView ?? (sections.isEmpty ? '' : sections.first.id)}',
        items: [for (final section in sections) SectionJump(
        key: 'settings-link-${section.id}', label: section.title,
        onPressed: () => _jump(section.id))]),
      Expanded(child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: SingleChildScrollView(
        key: PageStorageKey('settings-${widget.pane}'), padding: AppSpacing.gutterAll,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final child in widget.children)
            if (child is SettingsTaskSection) Focus(key: _targets[child.id],
              focusNode: _focus[child.id], child: SettingsTaskSection(
                id: child.id, title: child.title,
                initiallyExpanded: child.initiallyExpanded, controller: _controllers[child.id], children: child.children))
            else child,
        ])))),
    ]);
  }
}
