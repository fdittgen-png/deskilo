-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_charge_month_v1(p_workspace_id uuid, p_member_id uuid, p_period text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
begin
  select * into v_actor from public.members where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null or not exists (select 1 from public.members m where m.id = p_member_id and m.workspace_id = p_workspace_id)
     or (v_actor.id <> p_member_id and not (v_actor.is_admin or v_actor.is_owner or public.has_permission(p_workspace_id, 'manageServices'))) then
    raise exception 'not allowed to record a service for this person' using errcode = 'DKN01';
  end if;
  if p_period is null or p_period !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
    raise exception 'period must be a month YYYY-MM' using errcode = 'DKN02';
  end if;
  return jsonb_build_object('period', p_period, 'bill_period', public.member_open_charge_period(p_member_id, p_period));
end
$function$
