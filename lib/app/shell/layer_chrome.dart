// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 — two design languages, one app.
//
// The Me layer is the person's: DesKilo's own ink-blue, never a
// workspace's brand colour and never a workspace's development strip. A
// space is the space's: its colour, and its strip when it is a rehearsal
// space (#917). Which one a screen belongs to is decided HERE, above the
// navigator, from the route on top — so a page pushed from Me (Linked
// accounts, Privacy, a public space page) wears the Me layer too, and
// nobody has to remember to theme it.
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/me_kit/me_theme.dart';
import '../../core/ui/me_kit/me_tokens.dart';
import '../../features/me/providers/personal_shell_providers.dart';
import '../route_classes.dart';
import '../theme.dart';
import 'development_banner.dart';

class LayerChrome extends StatefulWidget {
  const LayerChrome({
    super.key,
    required this.router,
    required this.animations,
    required this.child,
  });

  final GoRouter router;
  final bool animations;
  final Widget child;

  @override
  State<LayerChrome> createState() => _LayerChromeState();
}

class _LayerChromeState extends State<LayerChrome> {
  late bool _me = _isMe();

  bool _isMe() {
    final delegate = widget.router.routerDelegate;
    return delegate.currentConfiguration.isNotEmpty &&
        isPersonalLayer(widget.router.state.uri.path);
  }

  /// The layer changes in the frame that shows the page: what a page opens as it arrives wears its own layer. Where the
  /// delegate announces a route while the Router itself is building, the layer is read again after that frame.
  void _routed() {
    if (_isMe() == _me) return;
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      setState(() => _me = !_me);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isMe() != _me) setState(() => _me = !_me);
    });
  }

  @override
  void initState() {
    super.initState();
    widget.router.routerDelegate.addListener(_routed);
  }

  @override
  void didUpdateWidget(LayerChrome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.router != widget.router) {
      oldWidget.router.routerDelegate.removeListener(_routed);
      widget.router.routerDelegate.addListener(_routed);
      _me = _isMe();
    }
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_routed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // One structure for both layers: switching changes the theme's data
    // and the strip, never the element tree the navigator lives in.
    final ambient = Theme.of(context);
    final dark = ambient.brightness == Brightness.dark;
    // The Consumer is always there, whatever the layer: the tree above the
    // navigator keeps one shape.
    return Consumer(
      builder: (context, ref, child) => Theme(
        data: !_me
            ? ambient
            : _meLayerTheme(
                dark: dark,
                personal: ref.watch(personalShellEnabledProvider),
              ),
        child: child!,
      ),
      child: DevelopmentBanner(hidden: _me, child: widget.child),
    );
  }

  /// The Me layer's theme: the product's ink-blue, or — under the personal
  /// shell — the personal tokens over the product's finish of the same
  /// brightness (core/theme/personal_theme.dart).
  ThemeData _meLayerTheme({required bool dark, required bool personal}) {
    final brand = personal
        ? MeTokens.light.accent
        : DeskiloTheme.meLayerSeed;
    final base = dark
        ? DeskiloTheme.dark(animations: widget.animations, brand: brand)
        : DeskiloTheme.light(animations: widget.animations, brand: brand);
    // #4921 -- the Me design language's tokens over the personal layer's derivation.
    return personal ? meThemeFrom(base) : base;
  }
}
