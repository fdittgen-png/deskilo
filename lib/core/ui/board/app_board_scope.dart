// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app around a board, a calendar or a project's chart: its words, its clock and its colours.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../calendar/calendar_item.dart' show CalendarGroup;
import '../../motion/motion.dart';
import '../../theme/entity_hues.dart';
import '../../time/clock.dart';
import '../adaptive/window_class.dart';
import '../app_date_picker.dart';
import '../calendar/calendar_group_style.dart';
import '../kit/kit_metrics.dart';
import 'board_words.dart';

class AppBoardScope extends ConsumerStatefulWidget {
  const AppBoardScope({
    required this.zone,
    required this.child,
    this.words = AppBoardWords.of,
    this.compact = false,
    super.key,
  });

  final BoardZone zone;
  final BoardWords Function(BuildContext context) words;

  /// Whether the business asked for a calendar that shows more at once.
  final bool compact;
  final Widget child;

  @override
  ConsumerState<AppBoardScope> createState() => _AppBoardScopeState();
}

class _AppBoardScopeState extends ConsumerState<AppBoardScope> {
  /// How tall an hour and a row are on a compact calendar.
  static const double _compact = 40;

  /// How tall a bar is for a mouse, with the space under it: its name and its time under one another.
  static const double _twoLines = 42;

  /// Whether a finger was the last to touch the board. Until something did, a narrow window is a phone's.
  bool? _touched;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), compact = widget.compact;
    final touch = _touched ?? !WindowClass.of(context).atLeast(WindowClass.expanded);
    const usual = BoardLook();
    return BoardScope(
      words: widget.words,
      zone: widget.zone,
      now: ref.watch(clockProvider).now,
      pickDay: _pickDay,
      child: Theme(
        data: theme.copyWith(
          extensions: [
            ...theme.extensions.values,
            BoardLook(
              tone: _toneOf,
              hourExtent: compact ? _compact : usual.hourExtent,
              rowExtent: compact && !touch ? _compact : usual.rowExtent,
              barExtent: touch
                  ? KitMetrics.minTarget + 2
                  : compact
                  ? usual.barExtent
                  : _twoLines,
              // none where the business or the device wants less of it
              motion: motionDuration(context, usual.motion),
            ),
          ],
        ),
        // once the finger is lifted: nothing moves away from under it
        child: Listener(
          onPointerUp: (event) => _pointed(touch: event.kind == PointerDeviceKind.touch),
          child: widget.child,
        ),
      ),
    );
  }

  void _pointed({required bool touch}) {
    if (touch != _touched) setState(() => _touched = touch);
  }

  /// The app's date picker: opened once however often it is asked for, and with the reader's own first day of the week.
  static Future<Day?> _pickDay(BuildContext context, Day from) async {
    final picked = await showAppDatePicker(
      context: context,
      initialDate: DateTime(from.year, from.month, from.dayOfMonth),
      firstDate: DateTime(from.year - 10),
      lastDate: DateTime(from.year + 10, 12, 31),
    );
    return picked == null ? null : Day.fromDate(picked);
  }

  /// A thing's own hue, or that of its family; what stands for nothing in particular is drawn in the app's colour.
  static Color _toneOf(ColorScheme scheme, Object? tone) => switch (tone) {
    final CalendarGroup group => calendarGroupColor(scheme, group),
    final String id when id.isNotEmpty => EntityHues.of(scheme.brightness, id),
    _ => scheme.primary,
  };
}
