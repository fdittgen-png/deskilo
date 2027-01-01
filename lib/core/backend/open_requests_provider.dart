// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../session/session_source.dart';
import 'open_requests.dart';

/// The unanswered requests of the account signed in, kept while the app runs: a form opened again goes on with the same
/// request. Another account starts with none, and the session read again for the same account keeps them.
final openRequestsProvider = Provider<OpenRequests>((ref) {
  // not read yet, the session answers as soon as it is asked: who is signed in does not change by listening
  final asked = ref.watch(sessionSourceProvider).currentUserId;
  ref.watch(sessionStateProvider.select((session) => session.hasValue ? session.value : asked));
  return OpenRequests();
});
