-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_files_claim_v1(p_lease_seconds integer)
 RETURNS TABLE(lease_token uuid, files jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  v_token uuid := gen_random_uuid();
begin
  insert into public.maintenance_state as s (job, lease_token, lease_until, last_attempt_at)
  values ('old-records-files', v_token, now() + make_interval(secs => greatest(p_lease_seconds, 1)), now())
  on conflict (job) do update set lease_token = excluded.lease_token, lease_until = excluded.lease_until, last_attempt_at = excluded.last_attempt_at
   where s.lease_until is null or s.lease_until <= now();
  if not found then return; end if;
  return query select v_token, coalesce((select jsonb_agg(jsonb_build_object('bucket', x.bucket, 'name', x.name)) from (
    select f.bucket, f.name from public.business_old_records r cross join lateral public.business_old_files(r.rooms) f
     where r.rows_gone_at is not null and r.done_at is null and not public.business_here_again(r.rooms) order by f.bucket, f.name limit 1000) x), '[]'::jsonb);
end
$function$
