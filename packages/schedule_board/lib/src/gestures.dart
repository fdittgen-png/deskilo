// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Who has the items of a board in hand: what a pointer does there is told to it, at places on the screen.
abstract interface class PointerTarget {
  void tap(Offset at);

  /// Takes what lies at [at], a finger once it has [pressed] on it.
  void take(Offset at, {bool pressed = false});

  /// Whether a finger at [at] pulls at an end of the chosen item.
  bool isKnob(Offset at);
  void takeKnob(Offset at);

  void carry(Offset at);
  void letGo();
  void putBack();
}

/// A mouse drags at once; a finger presses until the item comes loose, so a swipe still scrolls, and pulls at once at the
/// knobs of the item it chose. Where nothing can be carried there is only the tap.
class BoardGestures extends StatelessWidget {
  const BoardGestures({required this.target, required this.carries, required this.child, super.key});

  final PointerTarget target;
  final bool carries;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    gestures: {
      TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
        TapGestureRecognizer.new,
        (r) => r.onTapUp = (details) => target.tap(details.globalPosition),
      ),
      if (carries) ...{
        PanGestureRecognizer: GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
          () => PanGestureRecognizer(supportedDevices: const {PointerDeviceKind.mouse}),
          (r) => _drags(r, target.take),
        ),
        LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
            supportedDevices: {...PointerDeviceKind.values}..remove(PointerDeviceKind.mouse),
          ),
          (r) => r
            ..onLongPressStart = (details) {
              unawaited(Feedback.forLongPress(context));
              target.take(details.globalPosition, pressed: true);
            }
            ..onLongPressMoveUpdate = ((details) => target.carry(details.globalPosition))
            ..onLongPressEnd = ((_) => target.letGo())
            ..onLongPressCancel = target.putBack,
        ),
        _Knob: GestureRecognizerFactoryWithHandlers<_Knob>(
          () => _Knob(target.isKnob),
          (r) => _drags(r, target.takeKnob),
        ),
      },
    },
    child: child,
  );

  void _drags(PanGestureRecognizer recognizer, void Function(Offset at) take) => recognizer
    ..dragStartBehavior = DragStartBehavior.down
    ..onStart = ((details) => take(details.globalPosition))
    ..onUpdate = ((details) => target.carry(details.globalPosition))
    ..onEnd = ((_) => target.letGo())
    ..onCancel = target.putBack;
}

/// A finger on a knob: it takes the pointer at once, for nobody pulls at the end of an item to scroll.
class _Knob extends PanGestureRecognizer {
  _Knob(this._isKnob) : super(supportedDevices: {...PointerDeviceKind.values}..remove(PointerDeviceKind.mouse));

  final bool Function(Offset at) _isKnob;

  @override
  bool isPointerAllowed(PointerEvent event) => super.isPointerAllowed(event) && _isKnob(event.position);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}
