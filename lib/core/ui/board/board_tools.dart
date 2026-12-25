// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page offers beside its board. The page says what there is; the room there is says how it stands: as named buttons,
// with only the first beside the menu, or all of them in the menu.
import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show ToolbarRoom;

import '../../theme/app_spacing.dart';
import '../kit/filled_sign_button.dart';

/// How a tool stands where there is room for all of them.
enum BoardToolPlace {
  /// The one thing most people come for.
  primary,

  /// Named, beside it.
  beside,

  /// Behind the three dots, at every width.
  menu,
}

@immutable
class BoardTool {
  const BoardTool({
    required this.toolKey,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.place = BoardToolPlace.menu,
  }) : _key = null;

  /// A tool known by [key], which it had before it stood among the tools.
  const BoardTool.keyed({
    required Key this._key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.place = BoardToolPlace.menu,
  }) : toolKey = '';

  /// What it is called in the key of its control.
  final String toolKey;
  final Key? _key;
  final IconData icon;
  final String label;

  /// Null while there is nothing to do with it.
  final VoidCallback? onPressed;
  final BoardToolPlace place;

  Key get key => _key ?? ValueKey('board-tool-$toolKey');
}

class BoardTools extends StatelessWidget {
  const BoardTools({
    required this.tools,
    required this.room,
    this.moreKey = const ValueKey('board-tools-more'),
    super.key,
  });

  final List<BoardTool> tools;
  final ToolbarRoom room;

  /// The key of the three dots.
  final Key moreKey;

  @override
  Widget build(BuildContext context) {
    final beside = [
      for (final tool in tools)
        if (switch (room) {
          ToolbarRoom.names => tool.place != BoardToolPlace.menu,
          ToolbarRoom.signs => tool.place == BoardToolPlace.primary,
          ToolbarRoom.menus => false,
        })
          tool,
    ];
    final behind = [
      for (final tool in tools)
        if (!beside.contains(tool)) tool,
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final tool in beside)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm),
            child: _button(tool),
          ),
        if (behind.isNotEmpty)
          MenuAnchor(
            // no wider than the window: a long name goes on in a second line
            crossAxisUnconstrained: false,
            menuChildren: [
              for (final (i, tool) in behind.indexed)
                MenuItemButton(
                  key: tool.key,
                  // the keys reach the menu from here: the arrows walk it, Esc closes it
                  autofocus: i == 0,
                  onPressed: tool.onPressed,
                  leadingIcon: Icon(tool.icon),
                  child: Text(tool.label),
                ),
            ],
            builder: (context, menu, _) => IconButton(
              key: moreKey,
              tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
              icon: const Icon(Icons.more_vert),
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            ),
          ),
      ],
    );
  }

  Widget _button(BoardTool tool) => switch (tool.place) {
    BoardToolPlace.primary when room == ToolbarRoom.names => FilledButton.icon(
      key: tool.key,
      onPressed: tool.onPressed,
      icon: Icon(tool.icon),
      label: Text(tool.label),
    ),
    BoardToolPlace.primary => FilledSignButton(
      key: tool.key,
      onPressed: tool.onPressed,
      tooltip: tool.label,
      icon: tool.icon,
    ),
    _ => OutlinedButton.icon(key: tool.key, onPressed: tool.onPressed, icon: Icon(tool.icon), label: Text(tool.label)),
  };
}
