// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/failure/app_failure.dart' show TypedRefusal;

/// This app reaches no server under the number a notice or a message names, so nobody can be asked where the business went.
class MoveServerUnknown implements TypedRefusal {
  const MoveServerUnknown();
}
