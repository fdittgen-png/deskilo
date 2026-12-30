-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ensure_usage_records(p_workspace_id uuid, p_period text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
  v_n int := 0;
  v_res public.reservations;
begin
  select timezone into v_tz from public.workspaces where id = p_workspace_id;
  v_tz := coalesce(v_tz, 'UTC');
  for v_res in
    select r.* from public.reservations r
     where r.workspace_id = p_workspace_id
       and r.ends_at < (select public.business_now(p_workspace_id))
       and r.status in ('reserved', 'checked_in', 'completed')
       and to_char(r.starts_at at time zone v_tz, 'YYYY-MM') = p_period
       and not exists (select 1 from public.usage_records u
                        where u.reservation_id = r.id)
  loop
    if public.upsert_usage_record(v_res.id) is not null then
      v_n := v_n + 1;
    end if;
  end loop;
  return v_n;
end;
$function$
