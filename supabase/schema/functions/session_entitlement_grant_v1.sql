-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_grant_v1(p_workspace_id uuid, p_request_id uuid, p_holder uuid, p_product_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_e public.session_entitlements;
  v_p public.session_entitlement_products;
  v_me uuid;
  v_today date;
begin
  if not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'a session product is granted by whoever manages the services');
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) > 200 then
    perform public.refuse('DKO07', '{"reason": "reason_too_long"}'::jsonb, 'a reason is at most 200 characters');
  end if;
  if p_request_id is null or btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKO07', '{"reason": "grant_reason"}'::jsonb, 'a grant names its request and says why');
  end if;
  select * into v_e from public.session_entitlements e where e.workspace_id = p_workspace_id and e.request_id = p_request_id;
  if v_e.id is not null then
    return jsonb_build_object('entitlement_id', v_e.id, 'state', v_e.state, 'replayed', true);
  end if;
  v_p := public.session_entitlement_product_for_sale(p_workspace_id, p_product_id, p_holder);
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  v_today := public.workspace_today(p_workspace_id);
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, granted_by_member_id, grant_reason, request_id)
  values (p_workspace_id, p_holder, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
          v_today + v_p.validity_days - 1, 'active', 'grant', v_me, btrim(p_reason), p_request_id)
  returning * into v_e;
  return jsonb_build_object('entitlement_id', v_e.id, 'state', v_e.state, 'replayed', false);
end;
$function$
