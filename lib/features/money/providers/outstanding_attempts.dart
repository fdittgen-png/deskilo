// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Commands about money that were sent and whose answer is not known. They
// belong to the account that sent them: a form opened again by that account
// goes on with the same request, another account starts with none.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';

/// The unanswered attempts of one [account], by the id of their document.
class OutstandingAttempts<T> {
  OutstandingAttempts(this.account);

  /// The account that sent them; null while nobody is known to be signed in.
  final String? account;

  final Map<String, T> _byDocument = {};

  /// The attempt about document [id]; null when none is unanswered.
  T? operator [](String id) => _byDocument[id];

  /// Keeps [attempt] about document [id] until its outcome is known.
  void operator []=(String id, T attempt) => _byDocument[id] = attempt;

  /// Forgets the attempt about document [id]: its outcome is known.
  void remove(String id) => _byDocument.remove(id);

  /// Whether [account] is the one signed in now. While the session is read
  /// again, or cannot be read, that is not known and nothing is to be sent.
  bool isSignedIn(WidgetRef ref) {
    final now = ref.read(authStateProvider);
    // #4414 kept: a command's precondition, not a view
    return !now.isLoading && !now.hasError && now.value != null && now.value == account;
  }
}

/// A provider of the unanswered attempts of the signed-in account, kept while
/// the app runs. The session read again for the same account keeps them.
Provider<OutstandingAttempts<T>> outstandingAttemptsProvider<T>() => Provider(
  (ref) => OutstandingAttempts<T>(ref.watch(authStateProvider.select((state) => state.value))),
);
