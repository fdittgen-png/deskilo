// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../instance/instance_jobs.dart';

/// The jobs of the Demo's server at [now], as a server with a year of work on it shows them: one invoice whose reminder is
/// stuck, files the clean-up found and left in place, a function nobody set up, and the others with nothing to do.
InstallationJobs demoInstallationJobs(DateTime now) {
  // the time of a day some days ago, and of this hour
  DateTime day(int ago) => DateTime(now.year, now.month, now.day - ago, 6, 15);
  final minute = DateTime(now.year, now.month, now.day, now.hour, now.minute);
  final hour = DateTime(now.year, now.month, now.day, now.hour);
  InstallationJob ran(String name, DateTime at, {int? done}) => InstallationJob(
    name: name,
    state: JobState.fine,
    lastRun: at,
    lastSuccess: at,
    done: done,
    doneSince: done == null ? null : day(30),
  );
  return InstallationJobs(
    scheduler: true,
    historySince: day(3),
    jobs: [
      InstallationJob(
        name: 'payment-reminders',
        state: JobState.stuck,
        lastRun: day(1),
        lastSuccess: day(1),
        done: 14,
        doneSince: day(30),
        stuck: 1,
        stuckSince: day(2),
        records: [
          (kind: 'invoice', id: '5b0c7a52-1f4e-4d8e-9a51-0c6f2e9d7b31', reason: 'bad_value', since: day(2)),
        ],
      ),
      ran('billing-invoices', day(1)),
      ran('business-outbox', minute),
      InstallationJob(name: 'counter-journal-sign', state: JobState.notSetUp, lastRun: minute, lastSuccess: minute),
      ran('expense-schedules', day(1)),
      InstallationJob(
        name: 'invoice-originals-sweep',
        state: JobState.fine,
        lastRun: day(1),
        lastSuccess: day(1),
        found: 3,
      ),
      ran('member-terms', day(1)),
      ran('payment-reconcile', hour),
      ran('reminder-reconcile', hour, done: 14),
      ran('session-notices', minute, done: 212),
      ran('session-offers', minute, done: 9),
      ran('stock-cycle-counts', hour, done: 4),
    ],
  );
}
