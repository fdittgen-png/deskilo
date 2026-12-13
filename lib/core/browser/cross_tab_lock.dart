// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4960 -- one step at a time across the app's open copies: two browser tabs of the app are two apps sharing one storage,
// so a step that reads and then writes a stored entry runs under the browser's own lock of that entry's name (Web Locks),
// and a tab never lands between another tab's read and write. Only a web build has tabs; every other build runs the step
// as it is (its own steps already go one at a time).
export 'cross_tab_lock_stub.dart'
    if (dart.library.js_interop) 'cross_tab_lock_web.dart';

/// Runs a step under the lock [name], for every open copy of the app.
typedef CrossTabLock = Future<T> Function<T>(String name, Future<T> Function() step);
