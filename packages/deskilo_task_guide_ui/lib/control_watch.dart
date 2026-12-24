// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the control is that a guide's step points at. It looks only after a
// frame that the app drew anyway: while nothing is drawn nothing can have
// moved, so a quiet page costs nothing and no frame is asked for here.
//
// Two things are done after a frame. Reading the place of the control that is
// known already is cheap and happens each time, so the ring keeps up with a
// page that scrolls. Searching the element tree is not: an animation draws
// sixty frames a second, so a search waits until [controlSearchPause] has
// passed since the last one, and one that had to wait is made up for. Only
// while a person who asked to be shown the control waits for its page to open
// is it searched for after every frame, until it is there.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'control_names.dart';
import 'ui_tree.dart';

/// The least time between two searches of the page for the control a step
/// names, while the app keeps drawing.
const Duration controlSearchPause = Duration(milliseconds: 500);

/// Keeps an eye on one control of the page that is open: where it is, that it
/// is missing, or that there are several of its name.
class ControlWatch {
  /// [names] is how the host names its controls, [layerOf] the layer that
  /// [place] is measured in, [isHere] whether the
  /// page of the control is open, [isAwaited] whether the person waits for it
  /// to be shown, and [onLooked] is told after each search.
  ControlWatch({
    required this.names,
    required this.layerOf,
    required this.isHere,
    required this.isAwaited,
    required this.onLooked,
  });

  /// How the host names its controls.
  final ControlNames names;

  /// The layer the ring is drawn on; null while it is not laid out.
  final RenderObject? Function() layerOf;

  /// Whether the page the control belongs to is the one that is open.
  final bool Function() isHere;

  /// Whether the person asked for the control a moment ago and does not see it
  /// yet: it is a matter of a few seconds, so each frame is worth a search.
  final bool Function() isAwaited;

  /// Called when a search has ended, whatever it found.
  final VoidCallback onLooked;

  final ValueNotifier<Rect?> _place = ValueNotifier(null);
  String? _name;
  Element? _element;
  bool _several = false;
  bool _looked = false;

  /// Runs from each search until the next one may follow.
  Timer? _rest;

  /// Something was drawn since the last search.
  bool _due = false;

  /// A callback after the next frame is registered already.
  bool _listening = false;

  /// The name of the control that is watched; null while none is.
  String? get name => _name;

  /// Where the control is on the layer; null while it is not found.
  ValueListenable<Rect?> get place => _place;

  /// The control; null while it is not found or cannot be told from another.
  Element? get element => _element;

  /// Whether a person sees more than one control of the name.
  bool get several => _several;

  /// Whether the control was looked for and is not there to point at.
  bool get missing => _name != null && _looked && _place.value == null;

  /// Watches the control called [name] from the next frame on, or nothing
  /// more when it is null.
  void follow(String? name) {
    if (name == _name) return;
    _name = name;
    _rest?.cancel();
    _due = false;
    _element = null;
    _several = false;
    _looked = false;
    _place.value = null;
    _listen();
  }

  /// The controls of the name on the page that is open, searched for now.
  List<Element> find() => switch (_name) {
    final name? when isHere() => controlsNamed(name, names),
    _ => const [],
  };

  /// Searches now, without waiting for a frame.
  void look() {
    final found = find();
    final element = found.length == 1 ? found.single : null;
    _element = element;
    _several = found.length > 1;
    _looked = true;
    _place.value = _placeOf(element);
    _waitWith(due: false);
    onLooked();
  }

  /// Ends the watching for good.
  void dispose() {
    _name = null;
    _element = null;
    _rest?.cancel();
    _place.dispose();
  }

  /// Hears of the next frame; asks for none.
  void _listen() {
    if (_listening || _name == null) return;
    _listening = true;
    WidgetsBinding.instance.addPostFrameCallback(_afterFrame);
  }

  /// Follows the known control, and sees to it that what the frame may have
  /// changed is searched for: at once when no control is known.
  void _afterFrame(Duration _) {
    _listening = false;
    if (_name == null) return;
    _listen();
    final place = _placeOf(_element);
    if (place != null) _place.value = place;
    final resting = _rest?.isActive ?? false;
    if (place == null && (!resting || isAwaited())) {
      look();
    } else if (resting) {
      _due = true;
    } else {
      _waitWith(due: true);
    }
  }

  /// Lets [controlSearchPause] pass before the next search; [due] says that
  /// there is something to search for already.
  void _waitWith({required bool due}) {
    _due = due;
    _rest?.cancel();
    if (_name == null) return;
    _rest = Timer(controlSearchPause, () {
      if (_due) look();
    });
  }

  /// Where [element] is on the layer; null when it is on no page any more.
  Rect? _placeOf(Element? element) {
    if (element == null || !element.mounted) return null;
    final box = element.renderObject;
    final layer = layerOf();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    if (layer is! RenderBox || !layer.attached) return null;
    final origin =
        box.localToGlobal(Offset.zero) - layer.localToGlobal(Offset.zero);
    // A list keeps a control alive that it no longer lays out: it is nowhere,
    // and a place that equals nothing would be "moved" after every frame.
    return origin.isFinite ? origin & box.size : null;
  }
}
