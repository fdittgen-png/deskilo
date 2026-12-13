// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4834 — searching the guide where it is read: one field above the text.
// Typing lists the headings that match and the lines of text that do, each
// with the heading it belongs to (accents and case folded); Enter, or the
// next button, moves the guide to the next match; a match chosen in the
// list moves it there. Its own state: typing never rebuilds the guide.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_durations.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/guide_index.dart';

/// The most matches listed for one query.
const int _shownMatches = 200;

class GuideSearch extends StatefulWidget {
  const GuideSearch({required this.index, required this.onOpen, super.key});

  /// The guide being read; null until it is loaded.
  final GuideIndex? index;

  /// Moves the guide to a section.
  final ValueChanged<GuideSection> onOpen;

  @override
  State<GuideSearch> createState() => _GuideSearchState();
}

class _GuideSearchState extends State<GuideSearch> {
  final _text = TextEditingController();
  Timer? _wait;
  String _query = '';
  List<GuideMatch> _matches = const [];
  int _current = -1;

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _typed(String _) {
    _wait?.cancel();
    _wait = Timer(AppDurations.searchDebounce, _search);
  }

  void _search() {
    if (!mounted) return;
    final query = _text.text.trim();
    final index = widget.index;
    setState(() {
      _query = query;
      _current = -1;
      _matches = index == null || query.isEmpty
          ? const []
          : index.search(query).take(_shownMatches).toList();
    });
  }

  void _show(int i) {
    setState(() => _current = i);
    widget.onOpen(_matches[i].section);
  }

  /// Enter: the next match, from the first again after the last.
  void _next() {
    _wait?.cancel();
    if (_text.text.trim() != _query) _search();
    if (_matches.isEmpty) return;
    _show((_current + 1) % _matches.length);
  }

  void _clear() {
    _wait?.cancel();
    _text.clear();
    _search();
  }

  Widget _match(BuildContext context, int i) {
    final m = _matches[i];
    final index = widget.index!;
    return ListTile(
      key: ValueKey('help-search-match-$i'),
      dense: true,
      selected: i == _current,
      leading: Icon(m.inHeading ? Icons.title : Icons.notes),
      title: Text(m.text ?? m.section.title, maxLines: 2),
      subtitle: Text(
        m.inHeading
            ? index.headingOf(index.chapterOf(m.section)).title
            : m.section.title,
      ),
      onTap: () => _show(i),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final searching = _query.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: AppSpacing.gutterH.copyWith(top: AppSpacing.sm),
          child: Row(
            children: [
              Expanded(
                child: AppTextField(
                  key: const ValueKey('help-search-field'),
                  controller: _text,
                  label: l10n.helpSearchLabel,
                  hint: l10n.helpSearchHint,
                  prefixIcon: const Icon(Icons.search),
                  textInputAction: TextInputAction.search,
                  onChanged: _typed,
                  onSubmitted: (_) => _next(),
                ),
              ),
              if (searching && _matches.isNotEmpty) ...[
                Padding(
                  padding: AppSpacing.smH,
                  child: Text(
                    l10n.helpSearchPosition(_current + 1, _matches.length),
                    key: const ValueKey('help-search-position'),
                  ),
                ),
                IconButton(
                  key: const ValueKey('help-search-next'),
                  tooltip: l10n.helpSearchNext,
                  icon: const Icon(Icons.keyboard_arrow_down),
                  onPressed: _next,
                ),
              ],
              if (searching)
                IconButton(
                  key: const ValueKey('help-search-clear'),
                  tooltip: l10n.helpSearchClear,
                  icon: const Icon(Icons.close),
                  onPressed: _clear,
                ),
            ],
          ),
        ),
        if (searching && _matches.isEmpty)
          Padding(
            padding: AppSpacing.gutterAll,
            child: Text(
              l10n.helpSearchNothing(_query),
              key: const ValueKey('help-search-nothing'),
            ),
          ),
        if (_matches.isNotEmpty)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.3,
            ),
            child: ListView.builder(
              key: const ValueKey('help-search-matches'),
              shrinkWrap: true,
              itemCount: _matches.length,
              itemBuilder: _match,
            ),
          ),
        if (searching) const Divider(height: 1),
      ],
    );
  }
}
