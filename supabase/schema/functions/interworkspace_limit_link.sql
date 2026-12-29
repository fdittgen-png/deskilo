-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_limit_link(p_workspace_id uuid, p_link_id uuid, p_request_id uuid, p_confirmed boolean)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_side text;
  v_other uuid;
  v_state text;
begin
  perform public.interworkspace_request(p_request_id);
  perform public.interworkspace_writer(p_workspace_id);
  select x.side, x.other into v_side, v_other
    from (select 'seller' as side, l.target_workspace_id as other from public.billing_party_links l where l.id = p_link_id and l.workspace_id = p_workspace_id
          union all
          select 'buyer', l.target_workspace_id from public.party_links l where l.id = p_link_id and l.workspace_id = p_workspace_id and l.subject_kind = 'supplier') x;
  if v_side is null then raise exception 'unknown link' using errcode = 'DKQ01'; end if;
  if public.interworkspace_me(p_workspace_id) is null
     or public.has_permission(p_workspace_id, case v_side when 'seller' then 'issueInvoices' else 'managePurchases' end) is not true then
    raise exception 'what comes in by itself is settled by whoever writes these orders' using errcode = 'DKN01';
  end if;
  -- the pair first, as everything that takes over reads the setting with the pair held
  perform public.business_link_pair_lock(case v_side when 'seller' then p_workspace_id else v_other end, case v_side when 'seller' then v_other else p_workspace_id end);
  if v_side = 'seller' then select l.state into v_state from public.billing_party_links l where l.id = p_link_id for update;
  else select l.state into v_state from public.party_links l where l.id = p_link_id for update; end if;
  if p_confirmed and v_state <> 'confirmed' then raise exception 'the link is not confirmed' using errcode = 'DKQ22', detail = 'no_link'; end if;
  return v_side;
end;
$function$
