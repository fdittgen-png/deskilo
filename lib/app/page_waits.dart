// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A page asked for before the person's rights are known (open_rights.dart) keeps its address and shows the app's waiting
// view instead of its content. The redirects say which page waits; the host below draws it.
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/ui/async_read_body.dart';
import 'open_rights.dart';
import 'route_ownership.dart' show currentRouteOf;

/// The pages that wait for the person's rights, each with the questions to ask again once they are known.
class PageWaits extends ChangeNotifier {
  final Map<String, List<String? Function()>> _asked = {};
  bool _gone = false;

  /// Whether the page at [path] waits.
  bool holds(String path) => _asked.containsKey(path);

  /// The page at [path] waits; [answer] says where it goes then, null to stay.
  void hold(String path, String? Function() answer) {
    (_asked[path] ??= []).add(answer);
    _tell();
  }

  /// The router asks about [path] anew: what was held of it is answered now.
  void asks(String path) {
    if (_asked.remove(path) != null) _tell();
  }

  /// Asks for the page [router] shows. The router itself asks only about the page at the bottom of its stack, so one
  /// opened over it would wait for ever. What was held for pages the person has left is forgotten.
  void settle(GoRouter router) {
    if (_asked.isEmpty) return;
    final answers = _asked.remove(currentRouteOf(router).path) ?? const [];
    _asked.clear();
    final to = answers.map((answer) => answer()).nonNulls.firstOrNull;
    if (to != null) router.go(to);
    _tell();
  }

  // Said while the router redirects, which can be inside a build: heard after the frame.
  void _tell() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!_gone) notifyListeners();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// The app's one list of waiting pages.
final pageWaitsProvider = Provider<PageWaits>((ref) {
  final waits = PageWaits();
  ref.onDispose(waits.dispose);
  return waits;
});

/// Draws [child], the pages, and over a page that waits the waiting view, or why the rights could not be read with the
/// way to try again. The pages stay in the tree, so what was typed is there when the wait ends.
class PageWaitsHost extends ConsumerWidget {
  const PageWaitsHost({required this.path, required this.child, super.key});

  /// The path of the page shown.
  final String path;

  /// The navigator with the pages.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rights = ref.watch(openRightsProvider);
    final waits = ref.watch(pageWaitsProvider);
    return ListenableBuilder(
      listenable: waits,
      child: child,
      builder: (context, child) {
        final waiting = !rights.whole && waits.holds(path);
        return Stack(
          fit: StackFit.passthrough,
          children: [
            ExcludeFocus(
              excluding: waiting,
              child: Visibility(visible: !waiting, maintainState: true, child: child!),
            ),
            if (waiting)
              Positioned.fill(
                key: const ValueKey('page-waits'),
                child: Material(
                  child: SafeArea(
                    child: AsyncReadBody<void>(
                      value: switch (rights.error) {
                        // #4414 kept: handed to the shared view
                        final error? => AsyncError(error, StackTrace.empty),
                        null => const AsyncLoading(),
                      },
                      onRetry: () => readRightsAgain(ref),
                      data: (_) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
