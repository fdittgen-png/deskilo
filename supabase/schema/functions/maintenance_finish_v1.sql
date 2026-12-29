-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.maintenance_finish_v1(p_job text, p_lease_token uuid, p_started_at timestamp with time zone, p_counts jsonb, p_failures jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_state public.maintenance_state;
begin
  if p_counts is null or jsonb_typeof(p_counts) <> 'object'
     or jsonb_typeof(coalesce(p_failures, '[]'::jsonb)) <> 'array' then
    raise exception 'counts and failures are required' using errcode = 'DKX13', detail = 'request';
  end if;
  select * into v_state from public.maintenance_state where job = p_job for update;
  if not found or v_state.lease_token is distinct from p_lease_token then
    return false;
  end if;
  insert into public.maintenance_runs (job, started_at, counts, failures)
  values (p_job, coalesce(p_started_at, now()),
          (select coalesce(jsonb_object_agg(k, greatest(coalesce((v #>> '{}')::integer, 0), 0)), '{}'::jsonb)
             from jsonb_each(p_counts) as e(k, v)
            where jsonb_typeof(v) = 'number'),
          (select coalesce(jsonb_agg(jsonb_build_object('item', f ->> 'item', 'reason', f ->> 'reason')), '[]'::jsonb)
             from jsonb_array_elements(coalesce(p_failures, '[]'::jsonb)) f
            where f ->> 'reason' ~ '^[a-z_]+$'));
  -- the place moves to the last item this run was given, or back to the beginning, with the record and never without it
  update public.maintenance_state
     set lease_token = null, lease_until = null,
         place_created_at = handed_created_at, place_name = handed_name,
         handed_created_at = null, handed_name = null
   where job = p_job;
  return true;
end;
$function$
