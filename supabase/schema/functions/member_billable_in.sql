-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_billable_in(p_member_id uuid, p_period text, p_kind text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_m public.members;
  v_first date;
begin
  select * into v_m from public.members where id = p_member_id;
  if v_m.status in ('exited', 'pending') then
    if p_period is null or p_period !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then return false; end if;
    v_first := to_date(p_period || '-01', 'YYYY-MM-DD');
    return public.member_there_in_month(p_member_id, v_first)
           and (p_kind = 'usage' or not public.member_paused_on(p_member_id, v_first, v_m.status));
  end if;
  if v_m.id is null or v_m.status not in ('active', 'paused') then return false; end if;
  if p_kind = 'usage' then return true; end if;
  if p_period is null or p_period !~ '^[0-9]{4}-[0-9]{2}$' then return v_m.status = 'active'; end if;
  return not public.member_paused_on(p_member_id, to_date(p_period || '-01', 'YYYY-MM-DD'), v_m.status);
end;
$function$
