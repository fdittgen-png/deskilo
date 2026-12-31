// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1650 — the router's three continuation hooks, out of router.dart so
// the redirect closure stays the fact-collector it became in C3. Each
// is a deferred write of navigation state only: none touches a
// membership, a workspace, an MFA decision or a grant.
import 'dart:async';

import 'package:flutter/widgets.dart' show Router;
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../features/auth/providers/auth_providers.dart';
import '../features/profile/providers/profile_providers.dart';
import 'entry_intent.dart';
import 'entry_intents.dart';
import 'resume_places.dart';
import 'route_classes.dart';
import 'routes/me_adapters.dart' show arrivedAt;

/// A refresh makes GoRouter re-ask the top-level redirect about the LAST
/// REPORTED location, and the report lags the navigator by a frame.
/// While the providers settle after sign-in that is "where does /auth
/// go?" asked again and again from a screen the person has already
/// left — harmless while every answer was /reserve, and a way back to
/// /reserve once the answer depends on a continuation that is spent on
/// arrival. So a refresh re-asks about where the person IS: the stack the
/// navigator shows, which the Router itself would report after a frame.
///
/// #2911 — and it is asked from the live stack, never from its report:
/// the report is the stack encoded, and decoding it gives every pushed
/// page a new completer, so an awaited `push` never answered once a
/// refresh had run. Restored from the live list, a refresh that leaves
/// the person where they are keeps the stack as it is, answers included.
///
/// #5830 — and it takes the place of the page in the browser's history. Told
/// as a page of its own, every question left one more entry of the same page,
/// and Back seemed to do nothing until they were used up.
void reaskRedirect(GoRouter router) {
  final config = router.routerDelegate.currentConfiguration;
  if (config.isEmpty) return router.refresh();
  final context = router.routerDelegate.navigatorKey.currentContext;
  if (context == null) return router.restore(config);
  Router.neglect(context, () => router.restore(config));
}

/// A signed-out person's request is kept as the place to come back to —
/// when it validates, and when it is an ask rather than the default
/// location the app opens on. Off the routing frame: setting a provider
/// mid-redirect is modifying state while the tree is building.
void captureRequest(Ref ref, Uri requested, EntryIntent? current) {
  final location = EntryIntent.validatedLocation(requested.toString());
  if (location == null || location == current?.destination) return;
  final keeper = ref.read(resumeKeeperProvider);
  // Who signs out on their own start page asked for nothing, and the next person has their own.
  final left = keeper.startPage;
  keeper.startPage = null;
  if (location == left) return;
  // The default location is an ask only when a link opened the app there.
  if (Uri.parse(location).path == kDefaultHome) {
    if (!keeper.openedByLink) return;
    keeper.openedByLink = false;
  }
  final intents = ref.read(entryIntentsProvider.notifier);
  unawaited(Future.microtask(
    () => intents.capture(EntryIntent.openValidated(intents.nextId(), location)),
  ));
}

/// A continuation is spent when the person ARRIVES, read off the
/// router's own location — never off a redirect's decision, which is
/// applied later and can be re-decided from the old location before
/// it is. Registered on the router delegate; off its notification
/// frame for the same reason as the capture.
///
/// Nobody has arrived while their profile is still being read: it may send
/// them to the consent first, and the place they asked for comes after it.
void spendOnArrival(GoRouter router, Ref ref) {
  final intent = ref.read(entryIntentsProvider);
  if (intent == null || ref.read(authStateProvider).value == null) return;
  if (ref.read(myProfileProvider).isLoading) return;
  final wanted = Uri.parse(intent.destination ?? '');
  if (wanted.path.isEmpty || !arrivedAt(router.state.uri, wanted)) return;
  final id = intent.id;
  unawaited(
    Future.microtask(() => ref.read(entryIntentsProvider.notifier).consume(id)),
  );
}
