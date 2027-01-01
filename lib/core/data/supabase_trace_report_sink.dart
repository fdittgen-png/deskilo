// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4416 — the installation's door for error reports (`submit_trace_report_v1`,
// 0956). Its answer is read; a refusal (an assistant's session, nobody signed
// in) arrives as the client's exception and the reporter drops the report.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../trace/trace_report.dart';
import 'released_call.dart';

/// Sends error reports to one installation. An installation that has not taken
/// the update knows no number, or no name of what failed either: it gets the report without what it does not know.
class SupabaseTraceReportSink implements TraceReportSink {
  SupabaseTraceReportSink(this._client);

  static const _function = 'submit_trace_report_v1';

  final SupabaseClient _client;

  /// Set once the installation refused the number, so it is asked only once.
  bool _takesNoNumber = false;

  /// Set once the installation refused the name, so it is asked only once.
  bool _takesNoName = false;

  @override
  Future<TraceReportAnswer> submit(TraceReport report) async {
    final released = {
      'p_device_id': report.deviceId,
      'p_app_version': report.appVersion,
      'p_schema_version': report.schemaVersion,
      'p_platform': report.platform,
      'p_failure_type': report.failureType,
      'p_failure_code': report.failureCode,
      'p_stack': report.stack,
    };
    final number = report.number;
    if (number == null || _takesNoNumber) return _submitNamed(released, report.source);
    return callOrReleased(
      _client,
      function: '$_function with p_number',
      call: () => _send({...released, 'p_source': ?report.source, 'p_number': number}),
      released: () {
        _takesNoNumber = true;
        return _submitNamed(released, report.source);
      },
    );
  }

  /// The report without a number: with the name of what failed where the installation takes one.
  Future<TraceReportAnswer> _submitNamed(Map<String, Object?> released, String? source) async {
    // A report without a name is the call every installation knows.
    if (source == null || _takesNoName) return _send(released);
    return callOrReleased(
      _client,
      function: _function,
      call: () => _send({...released, 'p_source': source}),
      released: () {
        _takesNoName = true;
        return _send(released);
      },
    );
  }

  /// One call, its answer read.
  Future<TraceReportAnswer> _send(Map<String, Object?> params) async =>
      TraceReportAnswer.fromWire(
        await _client.rpc<Object?>(_function, params: params),
      );
}
