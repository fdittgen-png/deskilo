-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.scheduled_job_failed_v1(p_job text, p_number text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from public.scheduled_jobs() j where j.job = p_job) then
    return false;
  end if;
  insert into public.maintenance_state as s (job, failed_at, failure_number)
  values (regexp_replace(p_job, '^deskilo-', ''), now(),  -- real time: when the server function failed
          case when p_number ~ '^[a-z0-9]{8}$' then p_number end)
  on conflict (job) do update set failed_at = excluded.failed_at, failure_number = excluded.failure_number;
  return true;
end;
$function$
