// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A task refused because it would wait for itself over the links of others: the form offers no such task, but somebody else
// may have linked them since it was opened.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../domain/schedule_refusal_from_json.dart';

/// Whether [error] is the server's refusal of a link that would close a circle.
bool closesCircle(Object error) =>
    serverErrorCode(error) == DkCode.dkg11 &&
    scheduleRefusalFromJson(serverErrorDetails(error)) == ScheduleRefusal.circle;
