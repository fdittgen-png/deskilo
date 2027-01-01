// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';

/// What the Demo answered to the requests sent under an id, as the server keeps it: the same id with the same content is
/// answered with what the first one did ([T]), with other content it is refused.
class DemoAnsweredRequests<T extends Object> {
  final _kept = <String, ({String content, T answer})>{};

  /// The answer kept for [requestId]; null for an id that was not answered yet. Refused when it holds other [content].
  T? answerTo(String requestId, Object content) {
    final kept = _kept[requestId];
    if (kept == null) return null;
    if (kept.content != '$content') {
      throw const PostgrestException(
        message: 'this request id already holds another request',
        code: DkCode.dkg30,
      );
    }
    return kept.answer;
  }

  /// Keeps [answer] for [requestId], sent with [content], and answers it.
  T keep(String requestId, Object content, T answer) {
    _kept[requestId] = (content: '$content', answer: answer);
    return answer;
  }
}
