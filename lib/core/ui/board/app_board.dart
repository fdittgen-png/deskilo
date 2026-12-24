// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A board on a page of the app: the app's words, clock and colours around it, the line of tools above it, and what the
// page says while its entries are read or when they could not be. Every calendar of the app is one of these.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../shortcuts/app_shortcuts.dart';
import '../../shortcuts/shortcut_scope.dart';
import '../../state/keeps_shown_people.dart';
import '../../theme/app_spacing.dart';
import '../../time/clock.dart';
import '../async_read_body.dart';
import '../loading_view.dart';
import 'app_board_scope.dart';
import 'board_tools.dart';
import 'board_words.dart';

class AppBoard<T> extends ConsumerStatefulWidget {
  const AppBoard({
    required this.controller,
    required this.read,
    required this.items,
    required this.onRetry,
    required this.zone,
    this.words = AppBoardWords.of,
    this.compact = false,
    this.options = const BoardOptions(),
    this.hours,
    this.resourceHours = const {},
    this.resources = const [],
    this.editing,
    this.onOpen,
    this.onNew,
    this.action,
    this.sign,
    this.periods = BoardPeriod.values,
    this.forms = const [BoardForm.times, BoardForm.list],
    this.rows = const [],
    this.list,
    this.tip,
    this.filters,
    this.tools = const [],
    super.key,
  });

  final BoardController controller;

  /// How the read of the entries stands: that it is on its way, or why it failed, is said above the board.
  final AsyncValue<Object?> read;

  /// The entries of the controller's weeks as they were read last, also while they are read again and after that failed;
  /// null while nothing of these weeks was ever read.
  final List<BoardItem<T>>? items;

  /// Reads the entries again, after a failure and when a finger pulls the board down.
  final VoidCallback onRetry;
  final BoardZone zone;
  final BoardWords Function(BuildContext context) words;

  /// Whether an hour takes less room than usual.
  final bool compact;
  final BoardOptions options;
  final OpenHours? hours;
  final Map<String, OpenHours> resourceHours;
  final List<BoardResource> resources;
  final BoardEditing<T>? editing;
  final void Function(BoardItem<T> item)? onOpen;

  /// What the N key makes.
  final VoidCallback? onNew;
  final Widget? Function(BuildContext context, BoardItem<T> item)? action;
  final IconData? Function(BoardItem<T> item)? sign;
  final List<BoardPeriod> periods;
  final List<BoardForm> forms;

  /// What the rows can stand for, where there is a choice.
  final List<BoardRowsChoice> rows;

  /// The page's own list of the same entries, where it has a better one than the board's: a table with prices.
  final Widget? list;

  /// A help about this board, where the window has the height for it.
  final Widget? tip;

  /// What the entries are narrowed by, between the tools and the board.
  final Widget? filters;

  /// What the page offers beside the days and the views.
  final List<BoardTool> tools;

  @override
  ConsumerState<AppBoard<T>> createState() => _AppBoardState<T>();
}

class _AppBoardState<T> extends ConsumerState<AppBoard<T>> {
  /// The entries read last, which stand while a person steps on to the weeks beside them and these are on their way. What
  /// was refused or could not be read is let go, and so are the people of an earlier account or of before a recording.
  List<BoardItem<T>> _known = const [];

  /// Ends the pull of a finger once what it asked for has been read.
  Completer<void>? _pulled;

  Future<void> _pull() {
    widget.onRetry();
    return (_pulled ??= Completer()).future;
  }

  @override
  void didUpdateWidget(AppBoard<T> old) {
    super.didUpdateWidget(old);
    if (widget.read.isLoading || !old.read.isLoading) return;
    _pulled?.complete();
    _pulled = null;
  }

  @override
  Widget build(BuildContext context) {
    final read = widget.read, controller = widget.controller, keeps = ref.watch(keepsShownPeopleProvider);
    _known = widget.items ?? (read.isLoading && keeps ? _known : const []);
    final session = widget.editing?.session;
    return ShortcutScope(
      handlers: {
        AppShortcutId.today: () => controller.goTo(widget.zone.wallOf(ref.read(clockProvider).now()).day),
        AppShortcutId.previousPeriod: () => controller.step(-1),
        AppShortcutId.nextPeriod: () => controller.step(1),
        AppShortcutId.viewDay: () => controller.period = BoardPeriod.day,
        AppShortcutId.viewWeek: () => controller.period = BoardPeriod.week,
        AppShortcutId.viewMonth: () => controller.period = BoardPeriod.month,
        AppShortcutId.newRecord: ?widget.onNew,
        AppShortcutId.undo: ?session?.undo,
        AppShortcutId.redo: ?session?.redo,
      },
      child: AppBoardScope(
        words: widget.words,
        zone: widget.zone,
        compact: widget.compact,
        child: _UnderTools(
          // that a read failed is never scrolled away
          stays: read.hasError,
          tools: Padding(
            padding: AppSpacing.smH,
            child: BoardToolbar<T>(
              controller: controller,
              editing: widget.editing,
              periods: widget.periods,
              forms: widget.forms,
              rows: widget.rows,
              trailing: (room) => [BoardTools(tools: widget.tools, room: room)],
            ),
          ),
          tip: widget.tip,
          said: [
            ?widget.filters,
            if (read.hasError && !read.isLoading) ReadFailureBanner(error: read.error!, onRetry: widget.onRetry),
            SizedBox(
              height: AppSpacing.xxs,
              child: read.isLoading && _pulled == null
                  ? LinearProgressIndicator(
                      semanticsLabel: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
                    )
                  : null,
            ),
          ],
          board: RefreshIndicator(onRefresh: _pull, child: _board()),
        ),
      ),
    );
  }

  /// The days and the hours stand before anything is read and after a read that failed, which is said above; only a list
  /// has nothing to draw until then.
  Widget _board() => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final unknown = widget.items == null, asList = widget.controller.form == BoardForm.list;
      if (asList && !unknown && widget.list != null) return widget.list!;
      return Stack(
        fit: StackFit.expand,
        children: [
          ScheduleBoard<T>(
            controller: widget.controller,
            items: _known,
            complete: !unknown,
            resources: widget.resources,
            options: widget.options,
            hours: widget.hours,
            resourceHours: widget.resourceHours,
            editing: widget.editing,
            onOpen: widget.onOpen,
            action: widget.action,
            sign: widget.sign,
          ),
          if (unknown && asList && widget.read.isLoading) const LoadingView(),
        ],
      );
    },
  );
}

/// A board under its tools. These never take more than their share of the height and are scrolled where they are longer: a
/// message, a list of decisions. In a short window, a phone held sideways or one with its keyboard open, they make room
/// while the days are scrolled down and come back on the way up.
class _UnderTools extends StatefulWidget {
  const _UnderTools({
    required this.tools,
    required this.tip,
    required this.said,
    required this.stays,
    required this.board,
  });

  final Widget tools;
  final Widget? tip;

  /// What stands under the tools.
  final List<Widget> said;

  /// Whether something is said that has to be seen.
  final bool stays;
  final Widget board;

  @override
  State<_UnderTools> createState() => _UnderToolsState();
}

class _UnderToolsState extends State<_UnderTools> {
  static const double _short = 360;
  static const double _share = 0.6;

  bool _scrolledDown = false;

  bool _follow(UserScrollNotification scroll) {
    if (scroll.metrics.axis == Axis.vertical && scroll.direction != ScrollDirection.idle) {
      final down = scroll.direction == ScrollDirection.reverse;
      if (down != _scrolledDown) setState(() => _scrolledDown = down);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final short = room.maxHeight < _short, aside = short && _scrolledDown && !widget.stays;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            // outside the motion, which holds an earlier height for a moment: a phone that is turned
            constraints: BoxConstraints(maxHeight: room.maxHeight * _share),
            child: Growing(
              child: aside
                  ? const SizedBox(width: double.infinity)
                  : SingleChildScrollView(
                      primary: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [widget.tools, if (!short) ?widget.tip, ...widget.said],
                      ),
                    ),
            ),
          ),
          Expanded(
            child: NotificationListener<UserScrollNotification>(onNotification: _follow, child: widget.board),
          ),
        ],
      );
    },
  );
}
