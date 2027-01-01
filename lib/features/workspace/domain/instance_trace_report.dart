// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4416 — an error report as the installation's operator reads it
// (`instance_trace_reports_v1`, 0956): what the app sent, nothing more.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// How many reports the operator's list reads at a time.
const int traceReportsPageSize = 50;

/// One error report in the operator's list.
class InstanceTraceReport {
  const InstanceTraceReport({
    required this.id,
    required this.reportedAt,
    required this.appVersion,
    required this.platform,
    required this.failureType,
    required this.stack,
    this.schemaVersion,
    this.failureCode,
    this.source,
    this.supportNumber,
  });

  /// One row of the installation's answer.
  factory InstanceTraceReport.fromJson(Map<String, Object?> json) {
    final r = JsonReader.of(json, context: 'instance_trace_reports_v1');
    return InstanceTraceReport(
      id: r.string('id'),
      reportedAt: r.dateTime('reported_at'),
      appVersion: r.string('app_version'),
      schemaVersion: r.intOrNull('schema_version'),
      platform: r.string('platform'),
      failureType: r.string('failure_type'),
      failureCode: r.stringOrNull('failure_code'),
      source: r.stringOrNull('source'),
      supportNumber: r.stringOrNull('support_number'),
      stack: r.stringOr('stack'),
    );
  }

  final String id;
  final DateTime reportedAt;
  final String appVersion;
  final int? schemaVersion;
  final String platform;

  /// Where in the app and what kind (`money/StateError`).
  final String failureType;
  final String? failureCode;

  /// The program's own name for what failed (`myStatementProvider`), or null:
  /// an older app sends none, and an older installation keeps none.
  final String? source;

  /// The number the person was shown, or null: an older app sends none.
  final String? supportNumber;

  /// Redacted by the app before it was sent.
  final String stack;
}
