-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_place_bookable(p_workspace_id uuid, p_seat_id uuid, p_desk_id uuid, p_office_id uuid, p_level_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then return 'not authenticated'; end if;
  begin
    perform public.create_reservation(p_workspace_id => p_workspace_id, p_seat_id => p_seat_id,
      p_desk_id => p_desk_id, p_office_id => p_office_id, p_level_id => p_level_id,
      p_starts_at => p_from, p_ends_at => p_to);
    raise exception using errcode = 'P0001', message = 'mcp-availability-probe';
  exception when others then
    return case when sqlerrm = 'mcp-availability-probe' then null else sqlerrm end;
  end;
end;
$function$
