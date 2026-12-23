// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// The signed-in account of a test: another one can sign in, and the session
/// can be read again (`invalidate(authStateProvider)`) with the same one.
class TestSession {
  String? _account = 'user-1';
  final _changes = StreamController<String?>.broadcast();

  Stream<String?> _read() async* {
    yield _account;
    yield* _changes.stream;
  }

  /// Puts this session under the app.
  Override get override => authStateProvider.overrideWith((ref) => _read());

  /// Listens to the session for as long as [container] lives, as the app does.
  void follow(ProviderContainer container) => container.listen(authStateProvider, (_, _) {});

  /// Signs [account] in, in place of the one before.
  void signIn(String account) {
    _account = account;
    _changes.add(account);
  }
}
