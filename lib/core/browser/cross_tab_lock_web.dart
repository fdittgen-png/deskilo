// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Runs [step] while this tab holds the browser's exclusive lock [name]: another tab asking for it waits until [step] ends.
/// What [step] gives or throws comes back as it is. A browser without Web Locks runs [step] as it is.
Future<T> underCrossTabLock<T>(String name, Future<T> Function() step) async {
  final navigator = web.window.navigator;
  if (!(navigator as JSObject).has('locks')) return step();
  final outcome = Completer<T>();
  // the lock is held until the promise this returns settles: until the step ended, either way
  JSPromise<JSAny?> held(JSAny? _) => step().then<void>(outcome.complete, onError: outcome.completeError).toJS;
  await navigator.locks.request(name, held.toJS).toDart;
  return outcome.future;
}
