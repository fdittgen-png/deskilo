-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_simultaneous_allowance(p_member_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_override int;
  v_raw text;
  v_ws int;
begin
  select m.max_simultaneous_reservations,
         w.booking_rules->>'simultaneous_reservations'
    into v_override, v_raw
    from public.members m
    join public.workspaces w on w.id = m.workspace_id
   where m.id = p_member_id;
  if v_override is not null then
    return least(greatest(v_override, 1), 20);
  end if;
  if v_raw is not null and trim(v_raw) ~ '^[0-9]+$' then
    v_ws := trim(v_raw)::int;
    if v_ws >= 1 then return least(v_ws, 20); end if;
  end if;
  return 1;
end;
$function$
