-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.assert_workspace_open(p_workspace_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text;
  v_open int[];
  v_day date;
  v_last date;
begin
  select timezone,
         coalesce((select array_agg(x::int)
                     from jsonb_array_elements_text(booking_rules->'open_weekdays') x),
                  array[1,2,3,4,5])
    into v_tz, v_open
    from public.workspaces where id = p_workspace_id;
  v_day := (p_starts_at at time zone v_tz)::date;
  v_last := ((p_ends_at - interval '1 second') at time zone v_tz)::date;
  while v_day <= v_last loop
    if not (extract(isodow from v_day)::int = any(v_open)) then
      raise exception 'workspace is closed on % (weekday not open)', v_day using errcode = 'DKK01';
    end if;
    if exists (select 1 from public.closure_days
                where workspace_id = p_workspace_id and day = v_day) then
      raise exception 'workspace is closed on % (closure day)', v_day using errcode = 'DKK01';
    end if;
    v_day := v_day + 1;
  end loop;
end;
$function$
