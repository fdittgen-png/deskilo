// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A state of a page kept in its address (#3625: a record's address is
// `/<list>/<id>`; a state of a page goes in a query): read from the address,
// and written to it without a new history entry. Outside the app's router (a
// widget test pumping the page alone) there is no address: the page keeps
// the state itself.
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// The value of [key] in the page's address, or null.
String? addressQuery(BuildContext context, String key) {
  if (GoRouter.maybeOf(context) == null) return null;
  return GoRouterState.of(context).uri.queryParameters[key];
}

/// Writes [values] into the page's address without a new history entry; a
/// null value removes its key. False when the page is not under the app's
/// router. A page that lies under another one writes nothing: the address
/// shown is that of the page on top, and this one's would take its place.
bool setAddressQuery(BuildContext context, Map<String, String?> values) {
  final router = GoRouter.maybeOf(context);
  if (router == null) return false;
  final own = GoRouterState.of(context);
  if (own.pageKey != router.state.pageKey) return true;
  final next = addressWith(own.uri, values);
  if (next != own.uri) context.replace(next.toString());
  return true;
}

/// [uri] with [values] in its query, a null value removing its key; [uri] itself when that changes nothing.
Uri addressWith(Uri uri, Map<String, String?> values) {
  final query = {...uri.queryParameters};
  for (final MapEntry(:key, :value) in values.entries) {
    if (value == null) {
      query.remove(key);
    } else {
      query[key] = value;
    }
  }
  if (_same(query, uri.queryParameters)) return uri;
  // Built anew: `Uri.replace` reads a null query as "keep the old one", so
  // the last key could never be removed.
  return Uri(
    path: uri.path,
    queryParameters: query.isEmpty ? null : query,
    fragment: uri.hasFragment ? uri.fragment : null,
  );
}

bool _same(Map<String, String> a, Map<String, String> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
