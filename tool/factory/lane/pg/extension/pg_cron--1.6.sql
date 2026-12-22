-- SPDX-License-Identifier: AGPL-3.0-or-later
create schema cron;
create table cron.job (jobid bigserial primary key, schedule text not null, command text not null, nodename text not null default 'localhost', nodeport int not null default 5432,
  database text not null default current_database(), username text not null default current_user, active boolean not null default true, jobname text);
create unique index jobname_username_uniq on cron.job (jobname, username);
create table cron.job_run_details (jobid bigint, runid bigserial primary key, job_pid int, database text, username text, command text, status text, return_message text, start_time timestamptz, end_time timestamptz);
create function cron.schedule(job_name text, schedule text, command text) returns bigint language sql as
  $f$ insert into cron.job (jobname, schedule, command) values ($1, $2, $3) on conflict (jobname, username) do update set schedule = excluded.schedule, command = excluded.command returning jobid $f$;
create function cron.schedule(schedule text, command text) returns bigint language sql as $f$ insert into cron.job (schedule, command) values ($1, $2) returning jobid $f$;
create function cron.unschedule(job_id bigint) returns boolean language plpgsql as
  $f$ begin delete from cron.job where jobid = job_id; if not found then raise exception 'could not find valid entry for job ''%''', job_id; end if; return true; end $f$;
create function cron.unschedule(job_name text) returns boolean language plpgsql as
  $f$ begin delete from cron.job where jobname = job_name; if not found then raise exception 'could not find valid entry for job ''%''', job_name; end if; return true; end $f$;
create function cron.alter_job(job_id bigint, schedule text default null, command text default null, database text default null, username text default null, active boolean default null) returns void language sql as
  $f$ update cron.job j set schedule = coalesce($2, j.schedule), command = coalesce($3, j.command), database = coalesce($4, j.database), username = coalesce($5, j.username), active = coalesce($6, j.active) where j.jobid = $1 $f$;
