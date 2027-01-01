// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import 'motion.dart';

/// Centered progress indicator behind a short fade-in (#209): the spinner
/// starts fully transparent and fades in over [AppMotion.loadingFadeIn]
/// after the first frame, so loads that resolve quickly never flash a
/// spinner at all.
///
/// Drop-in replacement for the bare
/// `Center(child: CircularProgressIndicator())` idiom — same layout.
class LoadingView extends StatefulWidget {
  const LoadingView({this.below, super.key});

  /// What is said under the circle, faded in with it.
  final Widget? below;

  @override
  State<LoadingView> createState() => _LoadingViewState();
}

class _LoadingViewState extends State<LoadingView> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    // Post-frame, not immediate: the first frame must render at opacity 0
    // for the implicit animation to have a start state to fade from.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _visible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: AppMotion.loadingFadeInOf(context),
      child: Center(
        child: switch (widget.below) {
          null => const CircularProgressIndicator(),
          final below => Column(
            mainAxisSize: MainAxisSize.min,
            children: [const CircularProgressIndicator(), const SizedBox(height: AppSpacing.lg), below],
          ),
        },
      ),
    );
  }
}
