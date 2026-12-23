// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S8 -- Me's command bar (Ctrl K, ⌘K on a Mac): one field that finds a place, a person, a day or an action and
// does it. Results come grouped and labelled; ↑ and ↓ choose, Enter does, Esc closes and gives the keyboard back to
// where it was. What it finds is the caller's (MeCommands); the bar only shows and chooses.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/search_field.dart';
import '../../../../core/ui/open_modal.dart';
import 'me_tokens.dart';

/// One thing the bar can do.
@immutable
class MeCommand {
  const MeCommand({
    required this.id,
    required this.group,
    required this.icon,
    required this.label,
    required this.run,
    this.detail,
  });

  /// #5236 -- a row that only says something (a date that does not exist): it cannot be picked, the bar stays open
  /// and keeps what was typed.
  const MeCommand.note({required this.id, required this.group, required this.icon, required this.label})
      : run = null,
        detail = null;

  /// Names its row: `me-command-<id>`.
  final String id;

  /// The group it is listed in, by its label.
  final String group;
  final IconData icon;
  final String label;
  final String? detail;

  /// Does it, once the bar has closed; null for a note.
  final VoidCallback? run;
}

abstract final class MeCommandBar {
  /// Opens the bar: [find] answers what a query finds, [hint] says what can be found, [none] what an empty answer says.
  static Future<void> show(
    BuildContext context, {
    required List<MeCommand> Function(String query) find,
    required String hint,
    required String Function(String query) none,
  }) async {
    final picked = await showAppDialog<MeCommand>(
      context: context,
      builder: (_) => _Bar(find: find, hint: hint, none: none),
    );
    picked?.run?.call();
  }
}

class _Bar extends StatefulWidget {
  const _Bar({required this.find, required this.hint, required this.none});

  final List<MeCommand> Function(String query) find;
  final String hint;
  final String Function(String query) none;

  @override
  State<_Bar> createState() => _BarState();
}

class _BarState extends State<_Bar> {
  final _query = TextEditingController();
  late List<MeCommand> _found = widget.find('');
  int _chosen = 0;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search(String text) => setState(() {
    _found = widget.find(text.trim());
    _chosen = 0;
  });

  void _move(int by) {
    if (_found.isEmpty) return;
    setState(() => _chosen = (_chosen + by) % _found.length);
  }

  void _do([MeCommand? command]) {
    final picked = command ?? (_found.isEmpty ? null : _found[_chosen]);
    if (picked != null && picked.run != null) Navigator.of(context).pop(picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(
          top: MeLayout.commandTop,
          left: MeSpace.s4,
          right: MeSpace.s4,
        ),
        child: Material(
          key: const ValueKey('me-command-bar'),
          color: t.surface,
          borderRadius: MeRadius.panelAll,
          clipBehavior: Clip.antiAlias,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MeLayout.commandWidth,
              maxHeight:
                  MediaQuery.sizeOf(context).height - 2 * MeLayout.commandTop,
            ),
            decoration: BoxDecoration(
              borderRadius: MeRadius.panelAll,
              boxShadow: MeElevation.e3(t),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                        _move(1),
                    const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                        _move(-1),
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(MeSpace.s3),
                    // the form kit's field: its label is the hint, what the bar finds
                    child: NamedByHint(
                      controller: _query,
                      name: widget.hint,
                      child: AppTextField(
                        key: const ValueKey('me-command-field'),
                        controller: _query,
                        label: '',
                        hint: widget.hint,
                        autofocus: true,
                        textInputAction: TextInputAction.go,
                        prefixIcon: Icon(Icons.search, color: t.accent),
                        onChanged: _search,
                        onSubmitted: (_) => _do(),
                      ),
                    ),
                  ),
                ),
                Divider(height: 1, color: t.decorativeBorder),
                Flexible(child: _results(t, theme)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _results(MeTokens t, ThemeData theme) {
    if (_found.isEmpty) {
      return Padding(
        key: const ValueKey('me-command-none'),
        padding: const EdgeInsets.all(MeSpace.s6),
        child: Text(
          widget.none(_query.text.trim()),
          style: theme.textTheme.bodyMedium?.copyWith(color: t.secondaryText),
        ),
      );
    }
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(vertical: MeSpace.s2),
      children: [
        for (final (i, c) in _found.indexed) ...[
          if (i == 0 || _found[i - 1].group != c.group)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MeSpace.s4,
                MeSpace.s3,
                MeSpace.s4,
                MeSpace.s1,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  c.group,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: t.secondaryText)
                      .meSelected,
                ),
              ),
            ),
          // recorder-key-exempt: the row's own tile carries `me-command-<id>`
          _Row(command: c, chosen: i == _chosen, onTap: c.run == null ? null : () => _do(c)),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.command,
    required this.chosen,
    required this.onTap,
  });

  final MeCommand command;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final theme = Theme.of(context);
    final detail = command.detail;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2),
      child: Semantics(
        selected: chosen,
        child: ListTile(
          key: ValueKey('me-command-${command.id}'),
          minTileHeight: MeLayout.minTarget,
          shape: const RoundedRectangleBorder(
            borderRadius: MeRadius.controlAll,
          ),
          tileColor: chosen ? t.accentTint : null,
          leading: Icon(
            command.icon,
            color: chosen ? t.accent : t.secondaryText,
          ),
          title: Text(
            command.label,
            style: theme.textTheme.bodyLarge?.copyWith(color: t.text),
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: detail == null
              ? null
              : Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: t.secondaryText,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
          onTap: onTap,
        ),
      ),
    );
  }
}
