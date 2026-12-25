// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A settings page: sections, each a name with its explanation and a card of
// controls. The page is laid out from the room it is given, never from the
// window: in a narrow room a section's name stands above its card; where the
// room holds both, the name stands beside the card, so the names read down
// the left as the page's index and no control is stretched across a wide
// window.
//
// A section is the same widgets in the same places in both layouts (only the
// direction of its flex changes), so a resize keeps what was typed, the
// focus and a switch in flight. The page scrolls as a form (FormScroll): Tab
// walks the controls in the order they are built.
//
// A hub of settings areas (#4795, /settings) takes the cards layout instead:
// each section is one card holding its name, a line on its current state and
// its entries, and the cards stand in as many columns as the room holds, one
// on a phone.
import 'package:flutter/material.dart';

import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../adaptive/page_measures.dart';
import '../me_kit/me_columns.dart';
import '../me_kit/me_says.dart';
import '../me_kit/me_tokens.dart';
import 'bottom_action_bar.dart';
import 'form_scroll.dart';
import 'kit_card.dart';
import 'kit_metrics.dart';

//
// In Me the sections stand on the page itself, as everything of the person's own does: a quiet name over its lines.

/// The measures of a sectioned page.
abstract final class SectionedPageMetrics {
  // content-fit: a section name beside a card that keeps about the width of a form column, so a row of the card wraps no more than it does on a phone held sideways
  static const double besideMinWidth = 880;

  /// The widest the page is drawn, the names and the cards together.
  static const double maxWidth = 1120;

  /// The share of the page the names take beside the cards, and its bounds.
  static const double nameShare = 0.3;
  static const double nameMinWidth = 200;
  static const double nameMaxWidth = 320;

  /// Whether [room] holds a section's name beside its card.
  static bool beside(double room) => room >= besideMinWidth;

  // content-fit: a card of tiles keeps a tile's title and its trailing control on one line
  static const double cardMinWidth = 340;

  /// The most columns of cards: a wider room widens the cards.
  static const int maxColumns = 3;

  /// The columns of cards a page [width] wide holds.
  static int columns(double width) =>
      ((width + KitMetrics.gap) / (cardMinWidth + KitMetrics.gap))
          .floor()
          .clamp(1, maxColumns);

  /// The width of the names' column in a page [width] wide.
  static double nameWidth(double width) =>
      (width * nameShare).clamp(nameMinWidth, nameMaxWidth);
}

/// How a [SectionedPage] lays out its sections.
enum SectionLayout {
  /// Each section's name beside its card, or above it in a narrow room.
  beside,

  /// Each section one card with its name inside, the cards in columns.
  cards,
}

/// One section of a [SectionedPage].
@immutable
class PageSection {
  const PageSection({
    required this.id,
    required this.title,
    required this.children,
    this.description,
    this.help,
    this.action,
    this.padded = false,
    this.card = true,
  });

  /// Names the section's keys: `<page id>-section-<id>` (the whole section),
  /// `<page id>-card-<id>` (its card).
  final String id;
  final String title;

  /// What the section is for, under its title; in the cards layout, a line
  /// on its current state.
  final String? description;

  /// The help symbol beside the title.
  final Widget? help;

  /// The section's own action (Add …), under its name.
  final Widget? action;

  /// The controls, stacked in the card.
  final List<Widget> children;

  /// Whether the card pads its content: true for fields and text, false for
  /// tiles, which bring their own padding.
  final bool padded;

  /// Whether the content is drawn on a card; false for content that draws
  /// its own surfaces.
  final bool card;
}

/// [sections] as a settings page. [header] is drawn above them, in the
/// page's width (a notice, a hint); [actions] are the page's buttons (Save),
/// pinned under the scroll.
class SectionedPage extends StatelessWidget {
  const SectionedPage({
    required this.id,
    required this.sections,
    this.header = const [],
    this.actions = const [],
    this.controller,
    this.layout = SectionLayout.beside,
    super.key,
  });

  /// Names the page's keys.
  final String id;
  final List<PageSection> sections;
  final List<Widget> header;

  /// The page's buttons, the main one last: they share the width in a narrow
  /// room and stand at the end of the page's width in a wide one.
  final List<Widget> actions;

  /// The scroll controller, when the page drives its scrolling.
  final ScrollController? controller;

  final SectionLayout layout;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final inMe = Theme.of(context).extension<MeTokens>() != null;
      final cards = layout == SectionLayout.cards;
      final beside = SectionedPageMetrics.beside(box.maxWidth);
      final gutter = beside ? AppSpacing.xl : AppSpacing.screenGutter;
      final width = (box.maxWidth - 2 * gutter).clamp(
        0.0,
        cards
            ? kWorkAreaMaxWidth
            : beside
            ? SectionedPageMetrics.maxWidth
            : kFormColumnWidth,
      );
      return Column(
        children: [
          Expanded(
            child: FormScroll(
              key: ValueKey('$id-sections'),
              controller: controller,
              padding: inMe
                  ? const EdgeInsets.only(bottom: MeSpace.s6)
                  : EdgeInsets.fromLTRB(
                gutter,
                AppSpacing.lg,
                gutter,
                AppSpacing.xl,
              ),
              children: [
                if (inMe) _MeSections(page: this) else Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: width,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...header,
                        if (cards)
                          _CardColumns(
                            pageId: id,
                            sections: sections,
                            first: header.isEmpty,
                            columns: SectionedPageMetrics.columns(width),
                          )
                        else
                        for (final (i, section) in sections.indexed)
                          _Section(
                            key: ValueKey('$id-section-${section.id}'),
                            pageId: id,
                            section: section,
                            first: i == 0 && header.isEmpty,
                            beside: beside,
                            nameWidth: SectionedPageMetrics.nameWidth(width),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (actions.isNotEmpty && beside)
            _PageActions(gutter: gutter, width: width, actions: actions),
          if (actions.isNotEmpty && !beside) BottomActionBar(actions: actions),
        ],
      );
    },
  );
}

/// The sections of [page] in Me: each a heading, what it is for, and its lines on the page.
class _MeSections extends StatelessWidget {
  const _MeSections({required this.page});

  final SectionedPage page;

  @override
  Widget build(BuildContext context) {
    final quiet = Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText);
    return MeReadingColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final widget in page.header)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
              child: DefaultTextStyle.merge(style: quiet, child: widget),
            ),
          for (final section in page.sections)
            Column(
              key: ValueKey('${page.id}-section-${section.id}'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MeHeading(
                  section.title,
                  end: section.help == null && section.action == null
                      ? null
                      : Row(mainAxisSize: MainAxisSize.min, children: [?section.help, ?section.action]),
                ),
                if (section.description case final words?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(MeSpace.s4, 0, MeSpace.s4, MeSpace.s2),
                    child: Text(words, style: quiet),
                  ),
                Padding(
                  key: ValueKey('${page.id}-card-${section.id}'),
                  padding: EdgeInsets.symmetric(horizontal: section.padded ? MeSpace.s4 : 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: section.children),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// One section: its name and its card, in a row when [beside], stacked
/// otherwise. The same children in both, so their state survives the change.
class _Section extends StatelessWidget {
  const _Section({
    required this.pageId,
    required this.section,
    required this.first,
    required this.beside,
    required this.nameWidth,
    super.key,
  });

  final String pageId;
  final PageSection section;
  final bool first;
  final bool beside;
  final double nameWidth;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: section.children,
    );
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : AppSpacing.xl),
      child: Flex(
        direction: beside ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: beside
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: beside ? nameWidth : null,
            child: _SectionName(section: section, beside: beside),
          ),
          SizedBox.square(dimension: beside ? AppSpacing.xl : AppSpacing.sm),
          // A flex of none in the stacked layout: the column is as tall as
          // its content, inside a scroll that gives it no height.
          Flexible(
            flex: beside ? 1 : 0,
            fit: FlexFit.tight,
            child: KeyedSubtree(
              key: ValueKey('$pageId-card-${section.id}'),
              child: section.card
                  ? _SectionCard(padded: section.padded, child: content)
                  : content,
            ),
          ),
        ],
      ),
    );
  }
}

/// The cards layout: the sections in rows of [columns] cards, read along each
/// row, each card as tall as its own entries.
class _CardColumns extends StatelessWidget {
  const _CardColumns({
    required this.pageId,
    required this.sections,
    required this.first,
    required this.columns,
  });

  final String pageId;
  final List<PageSection> sections;
  final bool first;
  final int columns;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var start = 0; start < sections.length; start += columns)
        Padding(
          padding: EdgeInsets.only(
            top: first && start == 0 ? 0 : AppSpacing.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = start; i < start + columns; i++) ...[
                if (i > start) const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: i < sections.length
                      ? _CardSection(pageId: pageId, section: sections[i])
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
    ],
  );
}

/// One section as a card: its name and state line on top, its entries under.
class _CardSection extends StatelessWidget {
  const _CardSection({required this.pageId, required this.section});

  final String pageId;
  final PageSection section;

  @override
  Widget build(BuildContext context) {
    final entries = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: section.children,
    );
    return KeyedSubtree(
      key: ValueKey('$pageId-section-${section.id}'),
      child: _SectionCard(
        padded: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                KitMetrics.cardPadding,
                KitMetrics.cardPadding,
                KitMetrics.cardPadding,
                AppSpacing.xs,
              ),
              child: _SectionName(section: section, beside: false),
            ),
            KeyedSubtree(
              key: ValueKey('$pageId-card-${section.id}'),
              child: section.padded
                  ? Padding(
                      padding: const EdgeInsets.all(KitMetrics.cardPadding),
                      child: entries,
                    )
                  : entries,
            ),
          ],
        ),
      ),
    );
  }
}

/// A section's title with its help symbol, its explanation and its action.
class _SectionName extends StatelessWidget {
  const _SectionName({required this.section, required this.beside});

  final PageSection section;
  final bool beside;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final description = section.description;
    return Padding(
      // Beside its card, the title sits on the line of the card's first row.
      padding: EdgeInsets.only(top: beside ? AppSpacing.md : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Flexible(
                child: Semantics(
                  header: true,
                  child: Text(
                    section.title,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ),
              ?section.help,
            ],
          ),
          if (description != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (section.action case final action?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: action,
            ),
        ],
      ),
    );
  }
}

/// The card of a section: the kit's card, clipped to its corners, with a
/// surface of its own for the ink of the tiles in it.
class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.padded, required this.child});

  final bool padded;
  final Widget child;

  @override
  Widget build(BuildContext context) => KitCard(
    padding: EdgeInsets.zero,
    child: ClipRRect(
      borderRadius: AppRadius.xlAll,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: padded
              ? const EdgeInsets.all(KitMetrics.cardPadding)
              : const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: child,
        ),
      ),
    ),
  );
}

/// The page's buttons in a wide room: at the end of the page's width, each
/// as wide as its words.
class _PageActions extends StatelessWidget {
  const _PageActions({
    required this.gutter,
    required this.width,
    required this.actions,
  });

  final double gutter;
  final double width;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: gutter,
            vertical: KitMetrics.gap,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: width,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: KitMetrics.buttonGap,
                runSpacing: KitMetrics.buttonGap,
                children: actions,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
