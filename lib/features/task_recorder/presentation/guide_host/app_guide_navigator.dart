// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app's pages for the running guide: what guide_page.dart says of the
// address on screen, and the router opened through the one question that keeps
// typed work from being lost.
import 'package:deskilo_task_guide_ui/guide_navigator.dart';
import 'package:deskilo_task_recording/action_catalogue.dart'
    show isPagePattern;
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/observe/task_observer.dart';
import '../../../../core/ui/unsaved_changes_guard.dart' show LeaveGuards;
import 'guide_page.dart';

/// Answers the guide from the app's router.
class AppGuideNavigator implements GuideNavigator {
  /// The pages that [_router] shows.
  const AppGuideNavigator(this._router);

  final GoRouter _router;

  @override
  Listenable get changes => _router.routerDelegate;

  @override
  bool shows(String page) => showsGuidePage(_router.state, page);

  @override
  bool isOpen(String page) =>
      isAtGuideAddress(_router.state, page) ||
      isPagePattern(page) && isOnGuidePage(_router.state, page);

  @override
  bool lacksRecord(String page) =>
      _router.routerDelegate.currentConfiguration.isNotEmpty &&
      needsRecord(_router.state, page);

  @override
  bool get holdsInput => taskObserver.holdsUnsavedText;

  @override
  Future<bool> open(String page, {required bool ask, required bool atControl}) {
    final here = _router.state;
    // Me is one route: its tab opens by its own address, also from itself.
    final stays = atControl && here.uri.path != '/me';
    final address = stays ? null : guideAddressOf(here, page);
    if (address == null) return SynchronousFuture(true);
    return LeaveGuards.leave(
      () => _router.go(address),
      typedIn: ask ? _router.routerDelegate.navigatorKey.currentContext : null,
    );
  }
}
