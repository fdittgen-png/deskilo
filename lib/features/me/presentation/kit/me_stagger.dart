// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S9 -- an item of a stream appearing for the first time (ME_DESIGN_LANGUAGE.md §5.5 `stagger`): it rises a
// little and fades in, MeMotion.staggerStep after the item before it, the first MeMotion.staggerMaxItems only; a later
// item, and the same item rebuilt, is simply there. Only opacity and a transform move (§10.2). Under reduced motion
// every item is there at once.
import 'package:flutter/material.dart';

import '../../../../core/motion/motion.dart';
import 'me_tokens.dart';

class MeStagger extends StatefulWidget {
  const MeStagger({super.key, required this.index, required this.child});

  /// Where the item stands in its stream: its delay.
  final int index;
  final Widget child;

  /// How far an item rises as it appears, as a share of its own height.
  // content-fit: a short rise reads as "arriving" without crossing the item above
  static const double rise = 0.08;

  @override
  State<MeStagger> createState() => _MeStaggerState();
}

class _MeStaggerState extends State<MeStagger>
    with SingleTickerProviderStateMixin {
  late final AnimationController _appear = AnimationController(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final move = motionDuration(context, MeMotion.standard);
    if (move == Duration.zero || widget.index >= MeMotion.staggerMaxItems) {
      _appear.value = 1;
      return;
    }
    final wait = MeMotion.staggerStep * widget.index;
    _appear.duration = wait + move;
    final start = wait.inMicroseconds / _appear.duration!.inMicroseconds;
    _curve = CurvedAnimation(
      parent: _appear,
      curve: Interval(start, 1, curve: MeMotion.standardCurve),
    );
    _appear.forward();
  }

  CurvedAnimation? _curve;

  @override
  void dispose() {
    _curve?.dispose();
    _appear.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _curve ?? _appear;
    return FadeTransition(
      opacity: shown,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, MeStagger.rise),
          end: Offset.zero,
        ).animate(shown),
        child: widget.child,
      ),
    );
  }
}
