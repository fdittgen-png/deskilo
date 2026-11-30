-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.preview_series(p_workspace_id uuid, p_seat_id uuid, p_first_start timestamp with time zone, p_first_end timestamp with time zone, p_pattern text, p_until timestamp with time zone, p_desk_id uuid DEFAULT NULL::uuid, p_office_id uuid DEFAULT NULL::uuid, p_level_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_answer jsonb;
  v_detail text;
begin
  begin
    v_answer := public.create_series(p_workspace_id, p_seat_id, p_first_start, p_first_end,
      p_pattern, p_until, p_desk_id, p_office_id, p_level_id);
    raise exception using errcode = 'P0001', message = 'series-preview', detail = v_answer::text;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    if sqlerrm = 'series-preview' then
      return (v_detail::jsonb) - 'series_id';
    end if;
    raise;
  end;
end;
$function$
