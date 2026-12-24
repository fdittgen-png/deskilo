// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The shell's menu on a page outside the shell where a person starts (My settings, for somebody with one special
// right in a business without an Overview).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';

import '../../core/navigation/start_page_menu.dart';
import '../../features/events/providers/event_providers.dart';
import '../start_page.dart';
import 'desk_frame.dart' show shellTabsAt;
import 'shell_drawer.dart';

/// Gives the page at a path the menu when it is the person's start page.
final Override startPageMenuFromApp = startPageMenuProvider.overrideWith(
  (ref, path) => ref.watch(startPageProvider) == path ? _StartPageMenu(path) : null,
);

/// The menu every page of the shell opens, for the page at [path].
class _StartPageMenu extends ConsumerWidget {
  const _StartPageMenu(this.path);

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ShellDrawer.of(
    shellTabsAt(context, ref, GoRouter.of(context), path),
    pendingEvents: ref.watch(myPendingEventCountProvider).value ?? 0, // empty-ok: a count not read yet shows no badge
  );
}
