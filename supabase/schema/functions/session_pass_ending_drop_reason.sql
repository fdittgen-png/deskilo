-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_pass_ending_drop_reason(p_n session_notices)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_e public.session_entitlements;
begin
  if not public.feature_effective(p_n.workspace_id, 'sessionPasses') then
    return 'feature_off';
  end if;
  select * into v_e from public.session_entitlements e where e.workspace_id = p_n.workspace_id and e.id = p_n.entitlement_id;
  if v_e.id is null or v_e.state <> 'active' or v_e.member_id <> p_n.member_id
     or p_n.occasion is distinct from 'u' || v_e.valid_until
     or coalesce(v_e.sessions_left, 1) = 0 or public.session_pass_renewed(v_e) then
    return 'superseded';
  end if;
  if v_e.valid_until < public.workspace_today(p_n.workspace_id) then
    return 'lapsed';
  end if;
  if exists (select 1 from public.session_notice_choices c
              where c.workspace_id = p_n.workspace_id and c.member_id = p_n.member_id and c.kind = p_n.kind
                and not c.enabled) then
    return 'declined';
  end if;
  return null;
end;
$function$
