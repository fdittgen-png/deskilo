-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_main uuid := public.business_old_records_owner(p_workspace_id);
  v_rooms uuid[] := public.business_rest_rooms(v_main);
  d public.business_departures := public.business_old_records_departure(v_main);
  r public.business_old_records;
  v_asks timestamptz;
  v_lines bigint;
begin
  if d.id is null then return '{"state": "none"}'; end if;
  select * into r from public.business_old_records x where x.departure_id = d.id;
  v_asks := coalesce(r.asks_at, public.business_old_records_after(d.released_at));
  v_lines := public.business_old_records_count(v_rooms);
  return jsonb_build_object(
    'state', case when r.began_at is not null then 'runs' when r.agreed_at is not null then 'agreed' when v_asks <= now() then 'asks'
                  when v_asks - public.business_old_records_notice() <= now() then 'soon' else 'waits' end,
    'name', (select w.name from public.workspaces w where w.id = v_main), 'address', d.to_address, 'moved_at', d.released_at,
    'asks_at', v_asks, 'goes_at', r.goes_at, 'copied_at', d.copied_at, 'rows', d.copy_rows, 'files', d.copy_files,
    'people', (select count(distinct m.user_id) from public.members m where m.workspace_id = any (v_rooms) and m.user_id is not null and m.status <> 'exited'),
    'file_lines', v_lines, 'file_ready', r.file_waived_at is not null or coalesce(r.file_lines >= v_lines, false) or v_lines = 0);
end
$function$
