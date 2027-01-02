// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3607 (desk K2) — the address of an open record, `/<list>/:id`, as a child
// of its list's route. On a large window the child is an entry in the
// history that draws nothing: the list's page stays the one page on
// screen and draws the record in its pane (ListDetailScaffold), so the
// browser's Back closes the pane and the list keeps its state. Below large
// the child is the record as a page of its own over the list.
//
// Opening a record from the list pushes its address once; moving to the
// next record with the arrow keys replaces it, so Back never walks through
// every record looked at. Close goes to the list's own address, also after
// a direct link or a reload, where there is no list in the history.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../ui/adaptive/task_surface.dart' show taskOnScreen;
import '../ui/adaptive/window_class.dart';
import '../ui/unsaved_changes_guard.dart';
import 'address_query.dart';

/// The way out of a list and of its records (`onExit`): a form open at the side asks before what was typed is lost,
/// as a full page does.
Future<bool> leaveRecord(BuildContext _, GoRouterState _) => LeaveGuards.mayLeave();

/// Whether the window holds a record beside its list: a large window.
bool recordBesideList(BuildContext context) =>
    WindowClass.of(context).index >= WindowClass.large.index;

/// How many open records keep their kind in [_beside]: far more than anyone opens over one another, few enough that
/// the records of a long day are not all kept.
const _besideKept = 32;

/// The record pages built, the latest last, and whether each was drawn beside its list. All of them and not only the
/// last one: a customer's record and the invoice opened from it stand over one another, and each keeps its own kind.
final _beside = <LocalKey, bool>{};

/// The page of the record [state] names: nothing drawn beside a list on a
/// large window that has the list under it, else [page] as a page of its own. #4795 -- while a task is
/// open over it the record keeps the kind it has: a new kind is a new route,
/// and the navigator would close the task standing on the old one.
Page<void> recordPage(
  BuildContext context,
  GoRouterState state,
  Widget Function(String id) page,
) {
  final id = state.pathParameters['id'] ?? '';
  // opened over another page, its list is not under it to draw it beside itself
  final over = state.extra == _overMark;
  final beside =
      !over &&
      ((taskOnScreen ? _beside[state.pageKey] : null) ??
          recordBesideList(context));
  return besidePage(context, state, beside: beside, page: () => page(id));
}

/// The page of the entry [state]: where [beside] says that the window holds it beside its list, and that list is
/// under it, an entry in the history that draws nothing (#3629): the page under it reads the address and draws what it
/// names. Otherwise [page] as a page of its own: pushed from the overview or from a task there is no list to draw it,
/// and the address would change while the page stayed as it was.
Page<void> besidePage(
  BuildContext context,
  GoRouterState state, {
  required bool beside,
  required Widget Function() page,
}) {
  final router = GoRouter.maybeOf(context);
  final drawn = beside && (router == null || _listUnder(router, state.pageKey, state.matchedLocation));
  // removed first, so that a record built again counts as the latest
  _beside
    ..remove(state.pageKey)
    ..[state.pageKey] = drawn;
  if (_beside.length > _besideKept) _beside.remove(_beside.keys.first);
  if (drawn) return _BesidePage(key: state.pageKey);
  return MaterialPage<void>(key: state.pageKey, child: page());
}

/// The entries of the history in their order, those inside a shell in the shell's place.
Iterable<RouteMatch> _entries(List<RouteMatchBase> matches) sync* {
  for (final match in matches) {
    if (match is ShellRouteMatch) {
      yield* _entries(match.matches);
    } else if (match is RouteMatch) {
      yield match;
    }
  }
}

/// Whether one of [matches] was opened over another page (a push) and not gone to.
bool hasPushedPage(List<RouteMatchBase> matches) => _entries(matches).any((e) => e is ImperativeRouteMatch);

/// Whether the page under the entry [key] at [location] is the one that lists it: its address begins that location.
/// Entries beside their list draw nothing and are passed over. An entry the history does not hold yet counts as one
/// over its list, which is what a direct link gives it.
bool _listUnder(GoRouter router, LocalKey key, String location) {
  final entries = _entries(router.routerDelegate.currentConfiguration.matches).toList();
  final at = entries.indexWhere((e) => e.pageKey == key);
  if (at < 0) return true;
  for (final under in entries.take(at).toList().reversed) {
    if (_beside[under.pageKey] ?? false) continue;
    return location.startsWith('${under.matchedLocation}/');
  }
  return false;
}

/// Whether the page on top of [router] has the page that lists it under it: what stands beside that list needs no way
/// back to it, a page opened from elsewhere does.
bool listUnderTop(GoRouter router) {
  final top = _entries(router.routerDelegate.currentConfiguration.matches).lastOrNull;
  return top != null && _listUnder(router, top.pageKey, top.matchedLocation);
}

/// The record [path] names under [listPath] (`/x/a` → `a`), or null.
String? _recordIn(String path, String listPath) {
  final prefix = '$listPath/';
  if (!path.startsWith(prefix)) return null;
  final rest = path.substring(prefix.length);
  if (rest.isEmpty || rest.contains('/')) return null;
  return Uri.decodeComponent(rest);
}

/// Builds with the record open under [listPath], read from the router's
/// address: a push and a replace change the address without rebuilding the
/// list's page, so the page listens to the address itself.
class OpenRecord extends StatelessWidget {
  const OpenRecord({required this.listPath, required this.builder, super.key});

  final String listPath;
  final Widget Function(BuildContext context, String? id) builder;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        router.routerDelegate,
        router.routeInformationProvider,
      ]),
      builder: (context, _) =>
          builder(context, _recordIn(_topPath(router), listPath)),
    );
  }
}

/// #3842 — the address of the route on top. A record opened by a push is
/// the configuration's last match; the address the router reports back
/// after a rebuild is the configuration's base, without the record.
String _topPath(GoRouter router) {
  final delegate = router.routerDelegate;
  return delegate.currentConfiguration.isEmpty
      ? router.routeInformationProvider.value.uri.path
      : delegate.state.uri.path;
}

/// Opens [id] beside or over the list at [listPath]: one entry in the
/// history.
void openRecord(BuildContext context, String listPath, String id) =>
    context.push('$listPath/${Uri.encodeComponent(id)}');

/// Opens the record at [address] from a page that is NOT its list (a link on a movement's page, a
/// supplier's page, the passes' table). On a large window the record's own page draws nothing -- its
/// list draws it beside itself -- so a push from any other page would change the address and leave
/// that page on screen with nothing new (#4347): there the address is gone to, the list and the
/// record together, as the search does; the platform's Back returns to where the person was. Below
/// large the record is a page of its own and is pushed over where the person was.
void openRecordFrom(BuildContext context, String address) {
  if (recordBesideList(context)) {
    context.go(address);
  } else {
    unawaited(context.push(address));
  }
}

/// What [openRecordOver] sends with the address: the record is a page of its own at every width. A reload keeps the
/// address without it, and the record then opens beside its list.
const _overMark = 'record-over';

/// Opens the record at [address] as a page over the one the person is on, on a large window too: Back returns to
/// that page as it was left. For a page that holds something its address does not say (an open record without an
/// address of its own), which [openRecordFrom] would lose by leaving it.
void openRecordOver(BuildContext context, String address) => unawaited(visitRecordOver(context, address));

/// Opens the record as [openRecordOver] does, and ends when the person comes back from it: for a page that reads again
/// what may have changed there.
Future<void> visitRecordOver(BuildContext context, String address) => context.push<void>(address, extra: _overMark);

/// Shows [id] instead of the record open now (the arrow keys): no new entry.
void moveToRecord(BuildContext context, String listPath, String id) =>
    context.replace('$listPath/${Uri.encodeComponent(id)}');

/// The value of [key] in the address of the open record. A record drawn [beside] its list is built in the list's page,
/// whose own address does not say it.
String? recordQuery(BuildContext context, String key, {required bool beside}) =>
    beside ? GoRouter.maybeOf(context)?.state.uri.queryParameters[key] : addressQuery(context, key);

/// Writes [value] for [key] into the address of the open record without a new history entry, null removing it; [beside]
/// as in [recordQuery].
void setRecordQuery(BuildContext context, String key, String? value, {required bool beside}) =>
    setRecordQueries(context, {key: value}, beside: beside);

/// Writes several [values] into the address of the open record at once, as [setRecordQuery] writes one.
void setRecordQueries(BuildContext context, Map<String, String?> values, {required bool beside}) {
  if (!beside) {
    setAddressQuery(context, values);
    return;
  }
  final state = GoRouter.maybeOf(context)?.state;
  if (state == null) return;
  final next = addressWith(state.uri, values);
  if (next != state.uri) context.replace(next.toString(), extra: state.extra);
}

/// Closes the record: the list's own address.
void closeRecord(BuildContext context, String listPath) => context.go(listPath);

class _BesidePage extends Page<void> {
  const _BesidePage({super.key});

  @override
  Route<void> createRoute(BuildContext context) => _BesideRoute(this);
}

/// An entry in the history with nothing on screen: the list's page under it
/// stays the page a person sees and uses. The navigator asks every route
/// for an overlay entry; this one draws nothing and lets every pointer
/// through.
class _BesideRoute extends Route<void> {
  _BesideRoute(_BesidePage page) : super(settings: page);

  late final List<OverlayEntry> _entries = [
    OverlayEntry(builder: (_) => const IgnorePointer(child: SizedBox.shrink())),
  ];

  @override
  List<OverlayEntry> get overlayEntries => _entries;

  /// Nothing moves out of sight here, so the entry is over at once: one that never says so stays in the navigator's
  /// history, over the pages that are closed after it.
  @override
  bool didPop(void result) {
    final popped = super.didPop(result);
    navigator?.finalizeRoute(this);
    return popped;
  }

  @override
  void dispose() {
    for (final e in _entries) {
      if (e.mounted) e.remove();
      e.dispose();
    }
    super.dispose();
  }
}
