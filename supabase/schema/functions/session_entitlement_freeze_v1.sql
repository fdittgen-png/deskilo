-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_freeze_v1(p_workspace_id uuid, p_request_id uuid, p_entitlement_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_today date;
  v_e public.session_entitlements;
  v_f public.session_entitlement_freezes;
  v_days int;
begin
  if not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'only whoever manages the services freezes a session entitlement');
  end if;
  if not public.feature_effective(p_workspace_id, 'sessionPasses') then
    perform public.refuse('DKN01', null, 'the session passes are off');
  end if;
  select * into v_f from public.session_entitlement_freezes f where f.workspace_id = p_workspace_id and f.request_id = p_request_id;
  if v_f.id is not null then
    return jsonb_build_object('freeze_id', v_f.id, 'valid_until',
      (select e.valid_until from public.session_entitlements e where e.id = v_f.entitlement_id), 'replayed', true);
  end if;
  if p_request_id is null or p_from is null or p_to is null or p_to < p_from then
    perform public.refuse('DKO04', '{"reason": "dates"}'::jsonb, 'a freeze names its request and its dates, the first before the last');
  end if;
  v_today := public.workspace_today(p_workspace_id);
  if p_from < v_today then
    perform public.refuse('DKO04', '{"reason": "in_the_past"}'::jsonb, 'a freeze starts today or later');
  end if;
  select * into v_e from public.session_entitlements e where e.workspace_id = p_workspace_id and e.id = p_entitlement_id for update;
  if v_e.id is null or v_e.state <> 'active' then
    perform public.refuse('DKO04', '{"reason": "not_active"}'::jsonb, 'only an active session entitlement is frozen');
  end if;
  if v_e.valid_until is not null and v_e.valid_until < p_from then
    perform public.refuse('DKO04', '{"reason": "expired"}'::jsonb, 'an entitlement is frozen while it is valid');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  v_days := p_to - p_from + 1;
  begin
    insert into public.session_entitlement_freezes (workspace_id, entitlement_id, from_date, to_date, valid_until_before,
                                                    request_id, frozen_by_member_id)
    values (p_workspace_id, v_e.id, p_from, p_to, v_e.valid_until, p_request_id, v_me)
    returning * into v_f;
  exception when exclusion_violation then
    perform public.refuse('DKO04', '{"reason": "overlap"}'::jsonb, 'these dates overlap a freeze of the same entitlement');
  end;
  update public.session_entitlements set valid_until = valid_until + v_days, revision = revision + 1
   where id = v_e.id and valid_until is not null
  returning * into v_e;
  return jsonb_build_object('freeze_id', v_f.id, 'valid_until', v_e.valid_until, 'days', v_days, 'replayed', false);
end;
$function$
