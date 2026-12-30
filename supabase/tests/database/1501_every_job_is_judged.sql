-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Every job of the scheduler is judged: either it goes on after a record that cannot be done, and a test shows it, or it needs none,
-- for a reason that stands here. A new job on neither list fails. test/lint/every_job_is_judged_test.dart reads this same list and
-- compares it with the migrations, where there is no scheduler.
begin;
select plan(3);

create temp table judged (job text primary key, verdict text not null, because text not null);
-- goes_on: the pgTAP file that shows it. needs_none: the reason.
insert into judged (job, verdict, because) values
  ('deskilo-payment-reminders', 'goes_on', '1497_money_and_stock_jobs_go_on.sql'),
  ('deskilo-expense-schedules', 'goes_on', '918_invoices_by_themselves.sql'),
  ('deskilo-billing-invoices', 'goes_on', '918_invoices_by_themselves.sql'),
  ('deskilo-field-answer-holds', 'needs_none', 'deletes the held answers whose time is over in one statement'),
  ('deskilo-reminder-reconcile', 'goes_on', '1497_money_and_stock_jobs_go_on.sql'),
  ('deskilo-identity-status-drain', 'goes_on', '1498_linked_installation_jobs_go_on.sql'),
  ('deskilo-identity-status-reissue', 'goes_on', '1498_linked_installation_jobs_go_on.sql'),
  ('deskilo-membership-fact-tick', 'goes_on', '1498_linked_installation_jobs_go_on.sql'),
  ('deskilo-federation-retention', 'needs_none', 'deletes old rows, one statement for each of four tables'),
  ('deskilo-membership-snapshot-tick', 'goes_on', '1498_linked_installation_jobs_go_on.sql'),
  ('deskilo-settlement-poll', 'needs_none', 'posts to the function settlement-poll, which claims each account and keeps its own record'),
  ('deskilo-member-terms', 'goes_on', '425_dated_member_terms.sql'),
  ('deskilo-payment-reconcile', 'needs_none', 'deletes its old runs in one statement and posts to the function payment-reconcile, which claims each account and keeps its own record'),
  ('deskilo-invoice-originals-sweep', 'needs_none', 'posts to the function maintenance, which names each file it could not remove and goes on; 1500_every_file_gets_its_turn.sql holds that every file has its turn'),
  ('deskilo-einvoice-sweep', 'goes_on', '1497_money_and_stock_jobs_go_on.sql'),
  ('deskilo-stock-cycle-counts', 'goes_on', '1497_money_and_stock_jobs_go_on.sql'),
  ('deskilo-counter-journal-sign', 'needs_none', 'posts to the function counter-journal-sign when an entry waits for its signature'),
  ('deskilo-sessions-ahead', 'goes_on', '674_studio_timetable.sql'),
  ('deskilo-session-offers', 'goes_on', '1496_studio_jobs_go_on.sql'),
  ('deskilo-session-attendance', 'goes_on', '1496_studio_jobs_go_on.sql'),
  ('deskilo-session-notices', 'goes_on', '1496_studio_jobs_go_on.sql'),
  ('deskilo-session-deposit-holds', 'goes_on', '1496_studio_jobs_go_on.sql'),
  ('deskilo-class-purchase-holds', 'goes_on', '1496_studio_jobs_go_on.sql'),
  ('deskilo-session-join-requests', 'goes_on', '1496_studio_jobs_go_on.sql'),
  ('deskilo-session-room-hire', 'goes_on', '954_session_room_hire.sql'),
  ('deskilo-trace-timings-retention', 'needs_none', 'deletes the old time spans in one statement'),
  ('deskilo-einvoice-receive', 'needs_none', 'posts to the function receive-e-invoice, which claims each business and keeps its own record'),
  ('deskilo-clock-days', 'goes_on', '1528_the_clock_of_a_test_business.sql'),
  ('deskilo-take-on-values', 'needs_none', 'empties the old files that were brought along in one statement for the lines and one for the files'),
  ('deskilo-old-records', 'goes_on', '1526_old_records.sql'),
  ('deskilo-move-before', 'needs_none', 'deletes what member records held before somebody came, after thirty days, in one statement'),
  ('deskilo-whatsapp-group-marks', 'needs_none', 'deletes the old marks in one statement'),
  ('deskilo-business-outbox', 'needs_none', 'posts to the function business-outbox when a message is due; it takes each message under a lease of its own and books each answer'),
  ('deskilo-remote-link-secrets', 'needs_none', 'clears the secrets of ended links and expired invitations, one statement for each of three tables');

select is((select string_agg(c.jobname, ', ' order by c.jobname collate "C") from cron.job c
            where c.jobname like 'deskilo-%' and not exists (select 1 from judged j where j.job = c.jobname)), null,
  'every job stands on a list: a new one takes each record in a savepoint of its own, keeps what fails with maintenance_run_keep and names its test here with goes_on, or says with needs_none why it needs none');
select is((select string_agg(j.job, ', ' order by j.job collate "C") from judged j where not exists (select 1 from cron.job c where c.jobname = j.job)), null,
  'every line names a job there is: take out the line of a job that is gone');
select is((select string_agg(j.job, ', ' order by j.job collate "C") from judged j
            where not (j.verdict = 'goes_on' and j.because ~ '^[0-9]+_[a-z0-9_]+\.sql$') and not (j.verdict = 'needs_none' and char_length(j.because) >= 30)), null,
  'goes_on names a test, needs_none gives a reason in words');

select * from finish();
rollback;
