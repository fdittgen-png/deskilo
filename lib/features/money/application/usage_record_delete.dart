// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Asking to take a usage record away, once: while the answer is out, asking again is the same request.
import '../../../core/backend/open_requests.dart';
import '../domain/member_account_commands.dart';

/// Asks for the removal of the usage record [recordId]; answers the event of the request.
Future<String> askUsageRecordDelete(MemberAccountCommands commands, OpenRequests requests, String recordId) =>
    requests.send(
      ('usage record delete', recordId),
      (requestId) => commands.requestUsageRecordDelete(recordId, requestId: requestId),
    );
