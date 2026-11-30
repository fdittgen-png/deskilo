// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 C -- the canvas's pointer layer: a cell follows the pointer and a ghost outline snaps to the grid, a handle on
// the selected cell's corner resizes it. Touch starts a drag on a long press, so the page still scrolls on a phone; a
// mouse drags at once. Both end in the same edits the step buttons make (moveCellTo, resizeCellTo), so a drag can never
// make a layout the step buttons could not. The ghost and the handle are pointer aids, left out of semantics: the step
// buttons and the arrow keys are the accessible path.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import '../../../../core/theme/app_radius.dart';
import '../../domain/till_layout_edits.dart';

/// The touch target of the resize handle.
const double tillResizeHandleSize = 48;

/// The key of a step button under the grid: the visible twin of every drag here.
ValueKey<String> tillStepKey(TillCellStep step) =>
    ValueKey('till-layout-step-${step.name}');

/// A drag of a cell: [onStart] when it begins, [onMove] with the whole offset since then, [onEnd] when released.
class TillCellGestures extends StatefulWidget {
  const TillCellGestures({
    super.key,
    required this.onStart,
    required this.onMove,
    required this.onEnd,
    required this.child,
  });

  final VoidCallback onStart;
  final ValueChanged<Offset> onMove;
  final VoidCallback onEnd;
  final Widget child;

  @override
  State<TillCellGestures> createState() => _TillCellGesturesState();
}

class _TillCellGesturesState extends State<TillCellGestures> {
  var _total = Offset.zero;

  @override
  Widget build(BuildContext context) => GestureDetector(
    // touch, pen and mouse: a long press lifts the cell, so a phone's page still scrolls under a plain swipe
    // parity: till-layout-step-
    onLongPressStart: (_) => widget.onStart(),
    onLongPressMoveUpdate: (d) => widget.onMove(d.offsetFromOrigin),
    onLongPressEnd: (_) => widget.onEnd(),
    child: GestureDetector(
      // a mouse drags at once
      supportedDevices: const {PointerDeviceKind.mouse},
      onPanStart: (_) {
        _total = Offset.zero;
        widget.onStart();
      },
      onPanUpdate: (d) {
        _total += d.delta;
        widget.onMove(_total);
      },
      onPanEnd: (_) => widget.onEnd(),
      child: widget.child,
    ),
  );
}

/// The handle at the selected cell's bottom-right corner: dragging it changes the cell's span.
class TillResizeHandle extends StatefulWidget {
  const TillResizeHandle({
    super.key,
    required this.tooltip,
    required this.onStart,
    required this.onMove,
    required this.onEnd,
  });

  final String tooltip;
  final VoidCallback onStart;
  final ValueChanged<Offset> onMove;
  final VoidCallback onEnd;

  @override
  State<TillResizeHandle> createState() => _TillResizeHandleState();
}

class _TillResizeHandleState extends State<TillResizeHandle> {
  var _total = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) {
            _total = Offset.zero;
            widget.onStart();
          },
          onPanUpdate: (d) {
            _total += d.delta;
            widget.onMove(_total);
          },
          onPanEnd: (_) => widget.onEnd(),
          child: SizedBox.square(
            dimension: tillResizeHandleSize,
            child: Align(
              alignment: Alignment.bottomRight,
              child: Icon(Icons.open_in_full, size: 20, color: scheme.primary),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where a dragged cell would land: the outline colour where it fits, the error colour where it does not.
class TillDragGhost extends StatelessWidget {
  const TillDragGhost({super.key, required this.fits});

  final bool fits;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: DecoratedBox(
          key: ValueKey(
            fits ? 'till-layout-ghost-fits' : 'till-layout-ghost-refused',
          ),
          decoration: BoxDecoration(
            borderRadius: AppRadius.smAll,
            border: Border.all(
              color: fits ? scheme.outline : scheme.error,
              width: 2,
            ),
          ),
        ),
      ),
    );
  }
}
