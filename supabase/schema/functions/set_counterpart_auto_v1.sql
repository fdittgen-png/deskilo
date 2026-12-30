-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_counterpart_auto_v1(p_workspace_id uuid, p_link_id uuid, p_on boolean, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid := public.interworkspace_me(p_workspace_id);
  v_side text;
  v_other uuid;
  v_needs text;
  v_was record;
  v_by uuid;
  v_since timestamptz;
begin
  perform public.interworkspace_request(p_request_id);
  perform public.interworkspace_writer(p_workspace_id);
  select x.side, x.other into v_side, v_other
    from (select 'seller' as side, l.target_workspace_id as other from public.billing_party_links l where l.id = p_link_id and l.workspace_id = p_workspace_id
          union all
          select 'buyer', l.target_workspace_id from public.party_links l where l.id = p_link_id and l.workspace_id = p_workspace_id and l.subject_kind = 'supplier') x;
  if v_side is null then raise exception 'unknown link' using errcode = 'DKQ01'; end if;
  v_needs := case v_side when 'seller' then 'issueInvoices' else 'managePurchases' end;
  if v_me is null or public.has_permission(p_workspace_id, v_needs) is not true then
    raise exception 'what comes in by itself is settled by whoever writes these orders' using errcode = 'DKN01';
  end if;
  if p_on is null then raise exception 'on or off is required' using errcode = 'DKQ06', detail = 'on'; end if;
  if p_on then perform public.require_feature(p_workspace_id, 'interWorkspaceOrders'); end if;
  -- the pair first, as everything that takes over reads the setting with the pair held
  perform public.business_link_pair_lock(case v_side when 'seller' then p_workspace_id else v_other end, case v_side when 'seller' then v_other else p_workspace_id end);
  if v_side = 'seller' then select l.state, l.auto_accept_since as since, l.auto_accept_by as by_member into v_was from public.billing_party_links l where l.id = p_link_id for update;
  else select l.state, l.auto_accept_since as since, l.auto_accept_by as by_member into v_was from public.party_links l where l.id = p_link_id for update; end if;
  if p_on and v_was.state <> 'confirmed' then raise exception 'the link is not confirmed' using errcode = 'DKQ22', detail = 'no_link'; end if;
  if p_on then
    if exists (select 1 from public.members m where m.id = v_was.by_member and m.status = 'active' and public.member_has_permission(m.id, v_needs)) then
      v_by := v_was.by_member;
      v_since := v_was.since;
    else
      v_by := v_me;
      v_since := public.business_now(p_workspace_id);
    end if;
  end if;
  if v_side = 'seller' then
    update public.billing_party_links l set auto_accept = p_on, auto_accept_since = v_since, auto_accept_by = v_by
     where l.id = p_link_id and (l.auto_accept, l.auto_accept_since, l.auto_accept_by) is distinct from (p_on, v_since, v_by);
  else
    update public.party_links l set auto_accept = p_on, auto_accept_since = v_since, auto_accept_by = v_by
     where l.id = p_link_id and (l.auto_accept, l.auto_accept_since, l.auto_accept_by) is distinct from (p_on, v_since, v_by);
  end if;
  return jsonb_build_object('link_id', p_link_id, 'side', v_side) || public.interworkspace_auto_said(p_on, v_since, v_by) || public.interworkspace_limit_at(p_link_id);
end;
$function$
