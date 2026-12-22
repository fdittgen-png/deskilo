// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How many subscriptions a provider holds, for the tests that prove a change
// leaves none behind.
// ignore_for_file: invalid_use_of_internal_member, implementation_imports
import 'package:flutter_riverpod/src/internals.dart';

/// How many subscriptions [provider] holds in [container]: those on it
/// (its dependents, paused ones included) and those it holds on others.
///
/// Riverpod has no public reading of these; the element is internal.
({int dependents, int paused, int subscriptions}) subscriptionCountsOf(
  ProviderContainer container,
  $ProviderBaseImpl<Object?> provider,
) {
  final element = container.readProviderElement(provider);
  final dependents = element.dependents ?? const [];
  return (
    dependents: dependents.length,
    paused: dependents.where((s) => s.isPaused || !s.impl.active).length,
    subscriptions: element.subscriptions?.length ?? 0,
  );
}
