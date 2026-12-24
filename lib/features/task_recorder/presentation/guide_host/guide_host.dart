// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The live guide on the real app. The layer itself, its pane, its circle and
// its ring come from the package deskilo_task_guide_ui; here it is told what
// it has to know of this app: the session, the router, the pages, the names of
// the controls, the words, and whether another help speaks.
//
// It sits with the recording indicator above the navigator. The one help
// arbiter decides who speaks: a blocker on screen shrinks the pane to "resolve
// this first"; tips stay silent while a guide is open.
import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_arbiter.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/motion/motion.dart';
import '../../domain/page_catalogue.dart';
import '../../guide/guide_session.dart';
import '../ui_capture/ui_key_names.dart' show uiControlNames;
import '../ui_label_words.dart' show uiLabelsReadyProvider;
import 'app_guide_navigator.dart';
import 'app_guide_words.dart';

/// The layer above the navigator that shows the running guide of this app.
class GuideHostLayer extends ConsumerStatefulWidget {
  /// The layer over the pages of [router].
  const GuideHostLayer({super.key, this.router});

  /// The app's router: what the "Go to page" button opens a step's page
  /// through. Null where there is none (the button is then not offered).
  final GoRouter? router;

  @override
  ConsumerState<GuideHostLayer> createState() => _GuideHostLayerState();
}

/// Holds what the package's layer listens to for as long as the app runs.
class _GuideHostLayerState extends ConsumerState<GuideHostLayer> {
  /// What the session says, for a layer that knows no provider.
  late final ValueNotifier<GuideSessionState> _session;

  /// The pages of the router; null where there is none.
  GuideNavigator? _navigator;

  @override
  void initState() {
    super.initState();
    _session = ValueNotifier(ref.read(guideSessionProvider));
    ref.listenManual(
      guideSessionProvider,
      (_, session) => _session.value = session,
    );
    _navigator = _navigatorOf(widget.router);
  }

  @override
  void didUpdateWidget(GuideHostLayer old) {
    super.didUpdateWidget(old);
    if (!identical(old.router, widget.router)) {
      _navigator = _navigatorOf(widget.router);
    }
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  /// What the guide asks about pages, answered by [router].
  GuideNavigator? _navigatorOf(GoRouter? router) =>
      router == null ? null : AppGuideNavigator(router);

  @override
  Widget build(BuildContext context) {
    // The layer hears every change of the session itself. Built here again is
    // only what the app says to it, and that is asked for while a guide is open.
    final open = ref.watch(guideSessionProvider.select((s) => s.run != null));
    // A guide's steps read in the app's words: fetch them (once), and build
    // again when they are there.
    if (open) ref.watch(uiLabelsReadyProvider);
    final l10n = context.l10n;
    return GuideHost(
      session: _session,
      commands: ref.watch(guideSessionProvider.notifier),
      navigator: _navigator,
      pages: pageCatalogue,
      names: uiControlNames,
      words: (session) => AppGuideWords(l10n, session),
      blocked: open && ref.watch(helpSlotProvider) == HelpSlot.blocker,
      motion: MotionSettings.enabledOf(context),
    );
  }
}
