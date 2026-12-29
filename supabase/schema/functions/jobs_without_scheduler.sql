-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.jobs_without_scheduler()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('scheduler', false, 'history_since', null, 'jobs', jsonb_agg(
           jsonb_build_object('job', l.job, 'schedule', l.schedule, 'state', 'no_scheduler', 'by_app', l.by_app)
           order by l.job collate "C"))
    from public.scheduled_jobs() l
$function$
