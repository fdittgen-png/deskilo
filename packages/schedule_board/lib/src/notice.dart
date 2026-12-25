// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'growing.dart';
import 'look.dart';
import 'words.dart';

/// One line under a board, as wide as its words need: what was done, with the way back, or why something was not done, with
/// the nearest place that would do. The first goes by itself after a while; a refusal stays until it is read.
class BoardNotice<T> extends StatefulWidget {
  const BoardNotice({required this.editing, required this.tells, super.key});

  final BoardEditing<T> editing;

  /// What a change came to.
  final String Function(BoardChange<T> change) tells;

  static const _while = Duration(seconds: 8);

  /// The widest the line gets: a sentence and its button read in one look.
  static const double _widest = 560;

  @override
  State<BoardNotice<T>> createState() => _BoardNoticeState<T>();
}

class _BoardNoticeState<T> extends State<BoardNotice<T>> {
  /// The last change told, and whether it still is.
  BoardChange<T>? _last;
  bool _telling = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _last = widget.editing.session.undoes;
    widget.editing.addListener(_heard);
  }

  @override
  void didUpdateWidget(BoardNotice<T> old) {
    super.didUpdateWidget(old);
    if (old.editing == widget.editing) return;
    old.editing.removeListener(_heard);
    widget.editing.addListener(_heard);
  }

  @override
  void dispose() {
    widget.editing.removeListener(_heard);
    _timer?.cancel();
    super.dispose();
  }

  void _heard() => setState(() {
    final undoes = widget.editing.session.undoes;
    if (identical(undoes, _last)) return;
    _last = undoes;
    // a change that was taken back is told by the board itself
    _telling = undoes != null && !widget.editing.session.canRedo;
    _timer?.cancel();
    if (_telling && !MediaQuery.accessibleNavigationOf(context)) {
      _timer = Timer(BoardNotice._while, () => setState(() => _telling = false));
    }
  });

  @override
  Widget build(BuildContext context) {
    final session = widget.editing.session, words = BoardScope.wordsOf(context);
    final refusal = session.refusal, undo = _telling ? _last : null;
    final Widget? line;
    if (refusal != null) {
      line = _line(
        context,
        sign: Icons.info_outline_rounded,
        text: words.issue(refusal.because.issue, refusal.because.words),
        act: switch (refusal.because.instead) {
          null => null,
          final instead => (placementWords(context, instead), session.takeInstead),
        },
        onClose: session.dismiss,
      );
    } else if (undo != null) {
      line = _line(
        context,
        sign: Icons.check_rounded,
        text: widget.tells(undo.inverse),
        act: (words.undo, session.undo),
        onClose: () => setState(() => _telling = false),
      );
    } else {
      line = null;
    }
    return Growing(child: line ?? const SizedBox(width: double.infinity));
  }

  Widget _line(
    BuildContext context, {
    required IconData sign,
    required String text,
    required (String, VoidCallback)? act,
    required VoidCallback onClose,
  }) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: BoardNotice._widest),
            child: Material(
              color: scheme.inverseSurface,
              borderRadius: BorderRadius.circular(BoardLook.of(context).radius),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(sign, color: scheme.onInverseSurface, size: 20),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onInverseSurface)),
                      ),
                    ),
                    if (act != null)
                      TextButton(
                        onPressed: act.$2,
                        style: TextButton.styleFrom(foregroundColor: scheme.inversePrimary),
                        child: Text(act.$1),
                      ),
                    IconButton(
                      tooltip: BoardScope.wordsOf(context).dates.closeButtonTooltip,
                      onPressed: onClose,
                      color: scheme.onInverseSurface,
                      icon: const Icon(Icons.close_rounded),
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
