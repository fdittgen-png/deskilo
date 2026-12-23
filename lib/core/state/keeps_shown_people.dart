// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../privacy/recording_providers.dart';
import '../session/session_source.dart';

/// Whether a page may keep the people it read before beside a refresh that found no connection: not while the app is
/// filmed, and not once another account signed in while a page that asks stands open.
final keepsShownPeopleProvider = NotifierProvider.autoDispose<KeepsShownPeople, bool>(KeepsShownPeople.new);

/// Remembers the account the open pages began with. The lists are kept by business, not by account, so a failed read
/// cannot say whose list it still carries; the pages closed, the lists and this memory are gone together. A list of people
/// shown beside this one therefore never outlives its pages (an autoDispose provider).
class KeepsShownPeople extends Notifier<bool> {
  /// The first account seen, null until the session is read.
  String? _account;

  /// Whether another account, or none, was seen after it.
  bool _changed = false;

  @override
  bool build() {
    final account = ref.watch(sessionStateProvider.select((s) => s.value));
    if (_account != null && account != _account) _changed = true;
    _account ??= account;
    return !_changed && !ref.watch(recordingPrivacyProvider);
  }
}
