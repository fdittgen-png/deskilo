// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every page of Me stands in one frame, the calendar's (docs/design/ME_DESIGN_LANGUAGE.md §4): its name and its tools on
// one line, under it what it is narrowed by, then what could not be read, then the things themselves. Who knows one page
// knows where to look on the next.
import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show FirstThatFits, ToolbarRoom;

import '../board/board_tools.dart';
import '../kit/search_field.dart';
import '../under_tools.dart';
import 'me_tokens.dart';

/// What the shell around the pages lends to the head of each: the door to the other pages and the person themselves, where
/// the window has no room to keep them in sight.
class MePageScope extends InheritedWidget {
  const MePageScope({super.key, this.titled = true, this.start, this.above, this.end, required super.child});

  /// Whether a page says its own name; not under a shell that says it already.
  final bool titled;

  /// Before the name, over it, and at the end of the line. A page over another one has its way back at the start instead,
  /// and nothing at the end.
  final Widget? start;
  final Widget? above;
  final Widget? end;

  static MePageScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<MePageScope>();

  @override
  bool updateShouldNotify(MePageScope old) =>
      titled != old.titled || start != old.start || above != old.above || end != old.end;
}

/// What a page is searched with: a field beside its name where there is room, a sign that opens one where there is not.
@immutable
class MeSearch {
  const MeSearch({required this.hint, required this.onChanged, this.fieldKey, this.openKey, this.clearKey});

  final String hint;

  /// With every letter, and with nothing when the search is put away.
  final ValueChanged<String> onChanged;
  final Key? fieldKey;
  final Key? openKey;
  final Key? clearKey;
}

/// A page of Me: [title], [tools], what it is narrowed by, and its [child].
class MePage extends StatelessWidget {
  const MePage({
    super.key,
    required this.title,
    required this.child,
    this.about,
    this.face,
    this.onTitle,
    this.titleKey,
    this.back,
    this.inPanel = false,
    this.search,
    this.tools = const [],
    this.moreKey = const ValueKey('me-page-more'),
    this.narrowing = const [],
    this.said = const [],
    this.reading = false,
  });

  final String title;

  /// What is said quietly under the name: the day, how many there are, where a conversation takes place.
  final Widget? about;

  /// Whom or what the page is about, before its name.
  final Widget? face;

  /// What the name opens: the person, who is in a group.
  final VoidCallback? onTitle;

  /// The key of the name, or of the control it is.
  final Key? titleKey;

  /// The way back from a page that stands over another. A page that was opened over another one has it without saying so.
  final Widget? back;

  /// Whether it stands in a [MePanel] beside a list, which keeps the way to the other pages.
  final bool inPanel;
  final MeSearch? search;
  final List<BoardTool> tools;

  /// The key of the three dots behind which the tools stand that have no room.
  final Key moreKey;

  /// What the page is narrowed by, line by line.
  final List<Widget> narrowing;

  /// What a person has to know before they read on: a business that did not answer. It is never scrolled away.
  final List<Widget> said;

  /// Whether what is shown is being read again.
  final bool reading;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    return Scaffold(
      backgroundColor: inPanel ? t.surface : t.canvas,
      body: SafeArea(
        bottom: false,
        child: UnderTools(
          stays: said.isNotEmpty,
          tools: _Head(page: this),
          said: [...narrowing, ...said],
          reading: reading,
          child: child,
        ),
      ),
    );
  }
}

/// What stands beside a list, on the white of the dock: the conversation that is open.
class MePanel extends StatelessWidget {
  const MePanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: MeSpace.s2,
        top: MeSpace.s2,
        end: MeLayout.dockInset,
        bottom: MeLayout.dockInset,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: MeRadius.panelAll,
          boxShadow: MeElevation.e1(t),
          border: t.isDark ? Border.all(color: t.decorativeBorder) : null,
        ),
        child: ClipRRect(borderRadius: MeRadius.panelAll, child: child),
      ),
    );
  }
}

/// The line that names [page] and holds its tools.
class _Head extends StatefulWidget {
  const _Head({required this.page});

  final MePage page;

  @override
  State<_Head> createState() => _HeadState();
}

class _HeadState extends State<_Head> {
  final _typed = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _search({required bool on}) {
    if (!on && _typed.text.isNotEmpty) {
      _typed.clear();
      widget.page.search?.onChanged('');
    }
    setState(() => _searching = on);
  }

  @override
  Widget build(BuildContext context) {
    final back = _back(context), scope = _scope(context);
    final start = back ?? scope?.start, end = back == null ? scope?.end : null;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: MeLayout.headHeight),
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: start == null ? MeSpace.s4 : MeSpace.s1, end: MeSpace.s2),
        child: Row(
          children: [
            if (start != null) ...[start, const SizedBox(width: MeSpace.s1)],
            Expanded(
              child: FirstThatFits(
                children: [
                  _line(context, ToolbarRoom.names),
                  _line(context, ToolbarRoom.signs),
                  _line(context, ToolbarRoom.menus),
                ],
              ),
            ),
            if (end != null) ...[const SizedBox(width: MeSpace.s2), end],
          ],
        ),
      ),
    );
  }

  /// The shell's own controls, which a page in a panel leaves to the page beside it.
  MePageScope? _scope(BuildContext context) => widget.page.inPanel ? null : MePageScope.maybeOf(context);

  Widget? _back(BuildContext context) {
    final page = widget.page;
    if (page.back != null || page.inPanel) return page.back;
    return ModalRoute.of(context)?.impliesAppBarDismissal ?? false
        ? const BackButton(key: ValueKey('me-page-back'))
        : null;
  }

  Widget _line(BuildContext context, ToolbarRoom room) {
    final page = widget.page, search = page.search;
    if (search != null && _searching && room != ToolbarRoom.names) {
      return Row(
        children: [
          Expanded(child: _field(search, autofocus: true)),
          IconButton(
            key: search.openKey,
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            icon: const Icon(Icons.close_rounded),
            onPressed: () => _search(on: false),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: _Name(page: page, scope: _scope(context), over: page.inPanel || _back(context) != null),
        ),
        if (search != null)
          if (room == ToolbarRoom.names)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: MeSpace.s4),
              child: SizedBox(width: MeLayout.searchWidth, child: _field(search)),
            )
          else
            IconButton(
              key: search.openKey,
              tooltip: search.hint,
              icon: const Icon(Icons.search_rounded),
              onPressed: () => _search(on: true),
            ),
        if (page.tools.isNotEmpty) BoardTools(tools: page.tools, room: room, moreKey: page.moreKey),
      ],
    );
  }

  Widget _field(MeSearch search, {bool autofocus = false}) => AppSearchField(
    fieldKey: search.fieldKey,
    clearKey: search.clearKey,
    controller: _typed,
    hint: search.hint,
    autofocus: autofocus,
    pill: true,
    dense: true,
    onChanged: search.onChanged,
  );
}

class _Name extends StatelessWidget {
  const _Name({required this.page, required this.scope, required this.over});

  final MePage page;
  final MePageScope? scope;

  /// Whether the page stands over another one, or beside it: that one has the larger letters.
  final bool over;

  @override
  Widget build(BuildContext context) {
    final scope = this.scope;
    if (scope != null && !scope.titled) return const SizedBox.shrink();
    final t = MeTokens.of(context), text = Theme.of(context).textTheme, above = over ? null : scope?.above;
    // under the badge of a phone there is no room for the larger letters
    final style = over || above != null ? text.titleLarge : text.headlineSmall;
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?above,
        Semantics(
          header: true,
          child: Text(
            page.title,
            key: page.onTitle == null ? page.titleKey : null,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style?.copyWith(color: t.text).meDisplay,
          ),
        ),
        if (page.about case final about?)
          DefaultTextStyle.merge(
            style: text.bodySmall?.copyWith(color: t.secondaryText),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            child: about,
          ),
      ],
    );
    final face = page.face;
    final name = Padding(
      padding: const EdgeInsets.symmetric(vertical: MeSpace.s1),
      child: face == null
          ? words
          : Row(children: [face, const SizedBox(width: MeSpace.s3), Expanded(child: words)]),
    );
    final onTitle = page.onTitle;
    return onTitle == null
        ? name
        : InkWell(key: page.titleKey, onTap: onTitle, borderRadius: MeRadius.entryAll, child: name);
  }
}
