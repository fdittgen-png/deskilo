// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:markdown_widget/markdown_widget.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/links/link_launcher.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/page_back_button.dart';
import '../../../../core/ui/kit/page_title.dart';
import '../../domain/guide_index.dart';
import '../../providers/help_providers.dart';
import '../help_assets.dart';
import '../widgets/guide_contents.dart';
import '../widgets/guide_search.dart';

/// In-app help: the wiki user guide, bundled at build time and rendered
/// natively — fully offline, identical on Android, iOS, and F-Droid.
/// The outline button opens the contents by chapter; the field above the
/// text searches it (#4834).
class HelpScreen extends ConsumerStatefulWidget {
  const HelpScreen({super.key, this.topic, this.anchor});

  /// Deep link from a help hint (#606): once the markdown is loaded,
  /// jump to the first heading whose text contains this fragment
  /// (case-insensitive). No match = stay at the top, never crash.
  final String? topic;

  /// #1016 — the exact object to open: `user.money.vat.rates`. Resolved
  /// through the guide's anchor map to its heading, so the jump lands on
  /// the paragraph the help symbol names and not on the first heading
  /// that happens to contain the topic's words. Unknown anchor, or a
  /// bundle without the map: [topic] still decides.
  final String? anchor;

  @override
  ConsumerState<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends ConsumerState<HelpScreen> {
  final _toc = _ReadingToc();
  var _jumpScheduled = false;

  @override
  void dispose() {
    _toc.dispose();
    super.dispose();
  }

  /// Runs post-frame, after [MarkdownWidget] has generated the toc list.
  ///
  /// An anchor names one heading exactly; a topic is a fragment that may
  /// match several, first one wins. The anchor is tried first.
  void _jump({String? anchor, String? topic, Map<String, String> anchors = const {}}) {
    if (!mounted) return;
    // #4834 — the index knows which of two equal headings an anchor names.
    final section = anchor == null ? null : _index()?.sectionFor(anchor);
    if (section != null && _open(section)) return;
    final heading = anchor == null ? null : anchors[anchor];
    if (heading != null && heading.isNotEmpty) {
      final wanted = heading.toLowerCase().trim();
      for (final toc in _toc.tocList) {
        if (toc.node.childrenSpan.toPlainText().toLowerCase().trim() == wanted) {
          _toc.jumpToIndex(toc.widgetIndex);
          return;
        }
      }
    }
    if (topic != null) _jumpToTopic(topic);
  }

  void _jumpToTopic(String topic) {
    if (!mounted) return;
    // #4834 — a heading named exactly (a section found by search) first.
    final exact = guideFold(topic);
    for (final s in _index()?.sections ?? const <GuideSection>[]) {
      if (guideFold(s.title) == exact && _open(s)) return;
    }
    final needle = foldForSearch(topic);
    for (final toc in _toc.tocList) {
      // childrenSpan, not build(): h1/h2 builds wrap the text in a
      // WidgetSpan (divider layout) whose plain text is a placeholder.
      final heading = toc.node.childrenSpan.toPlainText();
      if (foldForSearch(heading).contains(needle)) {
        _toc.jumpToIndex(toc.widgetIndex);
        return;
      }
    }
  }

  GuideIndex? _index() => ref
      .read(guideIndexProvider(Localizations.localeOf(context).languageCode))
      .value;

  /// #4834 — jumps to [section]: the heading of the rendered guide with its
  /// title, the same occurrence of it when two share a title. False when the
  /// guide shows no such heading.
  bool _open(GuideSection section) {
    if (!mounted) return false;
    final wanted = guideFold(section.title);
    var seen = 0;
    for (final toc in _toc.tocList) {
      if (guideFold(toc.node.childrenSpan.toPlainText()) != wanted) continue;
      if (seen++ == section.occurrence) {
        _toc.jumpToIndex(toc.widgetIndex);
        return true;
      }
    }
    return false;
  }

  /// The ordinal of the heading being read: the last one at or above the
  /// top of the view.
  int _reading() {
    var current = 0;
    for (final toc in _toc.tocList) {
      if (toc.widgetIndex > _toc.top) break;
      current = toc.selfIndex;
    }
    return current;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final languageCode = Localizations.localeOf(context).languageCode;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(leading: PageBackButton.fallback(context),
        title: PageTitle(l10n.helpTitle),
        actions: [
          // The task wizard (recording, guides, task files) has its own
          // entry in the menus; Help keeps only what helps.
          IconButton(
            key: const ValueKey('help-support-title'),
            tooltip: l10n.supportTitle,
            icon: const Icon(Icons.support_agent),
            onPressed: () => supportBundlePage.open<void>(context, null),
          ),
          Builder(
            builder: (context) => IconButton(
              key: const ValueKey('help-toc-button'),
              icon: const Icon(Icons.toc),
              tooltip: l10n.helpContents,
              onPressed: () => Scaffold.of(context).openEndDrawer(),
            ),
          ),
        ],
      ),
      endDrawer: Drawer(
        child: SafeArea(
          // Built as the drawer opens: the chapter being read is open.
          child: Consumer(
            builder: (context, ref, _) {
              final index = ref.watch(guideIndexProvider(languageCode)).value;
              if (index == null) return const SizedBox.shrink();
              return GuideContents(
                index: index,
                current: _reading(),
                onOpen: (section) {
                  Scaffold.of(context).closeEndDrawer();
                  _open(section);
                },
              );
            },
          ),
        ),
      ),
      body: Builder(
        builder: (context) {
          final data = ref.watch(helpContentProvider(languageCode)).value;
          // Watched, not read: the map arrives asynchronously and the
          // jump must not run before it does.
          ref.watch(helpAnchorsProvider(languageCode));
          if (data == null) {
            // Asset loads in one frame; a spinner would only flash.
            return const SizedBox.shrink();
          }
          // #606 — the MarkdownWidget below fills the toc during THIS
          // frame's build; the jump must wait for the frame to finish.
          if (!_jumpScheduled &&
              (widget.topic != null || widget.anchor != null)) {
            _jumpScheduled = true;
            final anchors =
                ref.read(helpAnchorsProvider(languageCode)).value ?? const {};
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _jump(
                anchor: widget.anchor,
                topic: widget.topic,
                anchors: anchors,
              ),
            );
          }
          final guide = MarkdownWidget(
            data: data,
            tocController: _toc,
            // Selection leaves a pending SelectionArea timer (and help is
            // read-only anyway) — keep the tree timer-free for tests.
            selectable: false,
            padding: AppSpacing.gutterAll,
            config: (dark ? MarkdownConfig.darkConfig : MarkdownConfig.defaultConfig)
                .copy(configs: [
              LinkConfig(
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  decoration: TextDecoration.underline,
                ),
                // recorder-key-exempt: a link style inside the guide text.
                onTap: (url) {
                  // The guide's own links: `help:<anchor>` jumps to that
                  // section, `app:/route` opens the screen it names.
                  if (url.startsWith('help:')) {
                    _jump(
                      anchor: url.substring('help:'.length),
                      anchors: ref.read(helpAnchorsProvider(languageCode)).value ??
                          const {},
                    );
                    return;
                  }
                  if (url.startsWith('app:/')) {
                    context.go(url.substring('app:'.length));
                    return;
                  }
                  final uri = Uri.tryParse(url);
                  if (uri != null) unawaited(ref.read(linkLauncherProvider)(uri));
                },
              ),
            ]),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // #4834 — its own state and its own watch: typing and the
              // index arriving never rebuild the guide below.
              Consumer(
                builder: (context, ref, _) => GuideSearch(
                  index: ref.watch(guideIndexProvider(languageCode)).value,
                  onOpen: _open,
                ),
              ),
              Expanded(child: guide),
            ],
          );
        },
      ),
    );
  }
}

/// The contents controller, remembering which part of the guide is at the
/// top of the view (#4834: the drawer opens that chapter).
class _ReadingToc extends TocController {
  int top = 0;

  @override
  void onIndexChanged(int index) {
    top = index;
    super.onIndexChanged(index);
  }
}
