// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/motion/motion.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_tab_bar.dart';
import '../../../../core/ui/kit/sections_beside.dart';
import '../../../../core/ui/section_in_view.dart';

class SettingsTaskSection extends StatelessWidget {
  const SettingsTaskSection({required this.id, required this.title,
    required this.children, this.initiallyExpanded = true, this.controller, super.key});
  final String id, title;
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

/// #4844 -- a block of tiles that reads as loose rows on a phone (Help & about,
/// Sign out) but is one of the listed sections at the desk, never a header
/// drawn above whichever section is chosen.
/// #4844 -- the address word that names the section to bring to the top.
const _sectionParam = 'section';

class SettingsLooseSection extends StatelessWidget {
  const SettingsLooseSection({required this.id, required this.title, required this.children, super.key});
  final String id, title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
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
    final duration = motionDuration(context, kThemeAnimationDuration);
    _controllers[id]!.expand();
    _focus[id]!.requestFocus();
    if (duration != Duration.zero) { await Future<void>.delayed(duration); }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final target = _targets[id]?.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(target,
        duration: motionDuration(context, MotionTokens.standard));
    }
    _jumping = false;
  }
  @override
  Widget build(BuildContext context) {
    final sections = widget.children.whereType<SettingsTaskSection>().toList();
    for (final section in sections) {
      _controllers.putIfAbsent(section.id, ExpansibleController.new);
      _targets.putIfAbsent(section.id, GlobalKey.new);
      _focus.putIfAbsent(section.id, () => FocusNode(skipTraversal: true));
    }
    // #3619 — at the desk the sections are listed beside the one shown.
    if (WindowClass.of(context).index >= WindowClass.expanded.index) {
      return AddressedSections(
        id: 'settings-${widget.pane}',
        header: [for (final c in widget.children) if (c is! SettingsTaskSection && c is! SettingsLooseSection) c],
        sections: [for (final c in widget.children) ?switch (c) {
          final SettingsTaskSection s => BesideSection(id: s.id, title: s.title,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(s.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.md),
              ...s.children,
            ])),
          // Its tiles carry their own heading.
          final SettingsLooseSection s => BesideSection(id: s.id, title: s.title, child: s),
          _ => null,
        }],
      );
    }
    // #4844 -- a section named in the address (`?section=`) is brought to the top once.
    if (!_addressed) {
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
