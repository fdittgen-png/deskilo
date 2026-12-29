// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../instance/instance_jobs.dart';

/// The jobs of the Demo's server at [now], as a server with a year of work on it shows them: one invoice whose reminder is
/// stuck, files the clean-up found and left in place, a function nobody set up, and the others with nothing to do.
InstallationJobs demoInstallationJobs(DateTime now) {
  final minute = now.subtract(const Duration(seconds: 20));
  final hour = now.subtract(const Duration(minutes: 25));
  final morning = now.subtract(const Duration(hours: 5));
  final month = now.subtract(const Duration(days: 30));
  InstallationJob ran(String name, DateTime at, {int? done}) =>
      InstallationJob(name: name, state: JobState.fine, lastRun: at, lastSuccess: at, done: done, doneSince: done == null ? null : month);
  return InstallationJobs(
    scheduler: true,
    historySince: now.subtract(const Duration(days: 3)),
    jobs: [
      InstallationJob(
        name: 'payment-reminders',
        state: JobState.stuck,
        lastRun: morning,
        lastSuccess: morning,
        done: 14,
        doneSince: month,
        stuck: 1,
        stuckSince: now.subtract(const Duration(days: 2)),
        records: [
          (
            kind: 'invoice',
            id: '5b0c7a52-1f4e-4d8e-9a51-0c6f2e9d7b31',
            reason: 'bad_value',
            since: now.subtract(const Duration(days: 2)),
          ),
        ],
      ),
      InstallationJob(name: 'counter-journal-sign', state: JobState.notSetUp, lastRun: minute, lastSuccess: minute),
      ran('billing-invoices', morning),
      ran('business-outbox', minute),
      ran('expense-schedules', morning),
      InstallationJob(
        name: 'invoice-originals-sweep',
        state: JobState.fine,
        lastRun: morning,
        lastSuccess: morning,
        found: 3,
      ),
      ran('member-terms', morning),
      ran('payment-reconcile', hour),
      ran('reminder-reconcile', hour, done: 14),
      ran('session-notices', minute, done: 212),
      ran('session-offers', minute, done: 9),
      ran('stock-cycle-counts', hour, done: 4),
    ],
  );
}
