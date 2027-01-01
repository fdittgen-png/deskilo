// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5852 -- somebody taps a place on the shared tablet, chooses and walks away. The form asks whether they are still there,
// and closes when nobody answers.
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/form_patience.dart';

/// What a person says to the question.
enum _Answer { here, moreTime, nobody }

/// Watches over the form [child]: every touch and every key, also in a picker above it, starts the count again.
class LeftAlone extends StatefulWidget {
  const LeftAlone({
    super.key,
    required this.onLeft,
    required this.child,
    this.paused = false,
    this.patience = FormPatience.defaults,
  });

  /// Nobody is there: the form closes, whatever lies over it.
  final VoidCallback onLeft;

  /// Stops the count while a badge is being read or an answer is on its way.
  final bool paused;
  final FormPatience patience;
  final Widget child;

  @override
  State<LeftAlone> createState() => _LeftAloneState();
}

class _LeftAloneState extends State<LeftAlone> {
  late FormPatience _patience = widget.patience;
  Timer? _quiet;
  BuildContext? _question;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_touched);
    HardwareKeyboard.instance.addHandler(_typed);
    _count();
  }

  @override
  void didUpdateWidget(LeftAlone old) {
    super.didUpdateWidget(old);
    if (old.paused == widget.paused) return;
    _count();
    final question = _question;
    if (widget.paused && question != null) Navigator.of(question).pop(_Answer.here);
  }

  @override
  void dispose() {
    _quiet?.cancel();
    HardwareKeyboard.instance.removeHandler(_typed);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_touched);
    super.dispose();
  }

  void _touched(PointerEvent event) {
    // the question has its own answers
    if (event is PointerDownEvent && _question == null) _count();
  }

  /// A badge scanner types; the key goes on to whoever has the focus.
  bool _typed(KeyEvent event) {
    if (_question == null) _count();
    return false;
  }

  /// Starts the count from the beginning.
  void _count() {
    _quiet?.cancel();
    _quiet = widget.paused ? null : Timer(_patience.quiet, _ask);
  }

  Future<void> _ask() async {
    final answer = await showAppDialog<_Answer>(
      context: context,
      builder: (dialog) {
        _question = dialog;
        return StillThere(waits: _patience.answerFor(readOut: MediaQuery.accessibleNavigationOf(dialog)));
      },
    );
    _question = null;
    if (!mounted) return;
    if (answer == _Answer.nobody) return widget.onLeft();
    if (answer == _Answer.moreTime) _patience = widget.patience.longer;
    _count();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The seconds that are left are counted one by one.
const Duration _countdownTick = Duration(seconds: 1);

/// The question, and the seconds that are left to answer it.
@visibleForTesting
class StillThere extends StatefulWidget {
  const StillThere({super.key, required this.waits});

  final Duration waits;

  @override
  State<StillThere> createState() => _StillThereState();
}

class _StillThereState extends State<StillThere> {
  late int _left = widget.waits.inSeconds;
  late final Timer _second;

  @override
  void initState() {
    super.initState();
    _second = Timer.periodic(_countdownTick, (_) {
      if (_left > 1) return setState(() => _left--);
      _second.cancel();
      Navigator.of(context).pop(_Answer.nobody);
    });
  }

  @override
  void dispose() {
    _second.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const ValueKey('kiosk-still-there'),
      title: Text(l10n.kioskStillThereTitle),
      content: Text(
        l10n.kioskStillThereBody(_left),
        // read out once, not every second
        semanticsLabel: l10n.kioskStillThereBody(widget.waits.inSeconds),
      ),
      actions: [
        TextButton(
          key: const ValueKey('kiosk-still-there-more'),
          onPressed: () => Navigator.of(context).pop(_Answer.moreTime),
          child: Text(l10n.kioskStillThereMore),
        ),
        FilledButton(
          key: const ValueKey('kiosk-still-there-yes'),
          onPressed: () => Navigator.of(context).pop(_Answer.here),
          child: Text(l10n.kioskStillThereYes),
        ),
      ],
    );
  }
}
