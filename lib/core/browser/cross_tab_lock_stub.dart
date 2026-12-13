// SPDX-License-Identifier: AGPL-3.0-or-later

/// Runs [step]: a build without a page has no other tab to wait for.
Future<T> underCrossTabLock<T>(String name, Future<T> Function() step) => step();
