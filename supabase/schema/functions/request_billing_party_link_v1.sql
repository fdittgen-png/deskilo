-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_billing_party_link_v1(p_workspace_id uuid, p_member_id uuid, p_target_workspace_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l public.billing_party_links;
  v_me uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageBillingCustomers') then
    raise exception 'only someone who manages the billing customers asks for a link' using errcode = 'DKN01';
  end if;
  if p_request_id is null then
    raise exception 'a link request names its request id' using errcode = 'DKU07';
  end if;
  select * into l from public.billing_party_links where workspace_id = p_workspace_id and request_id = p_request_id;
  if l.id is not null then
    if l.member_id <> p_member_id or l.target_workspace_id <> p_target_workspace_id then
      raise exception 'this request id was used for another link' using errcode = 'DKU07';
    end if;
    return public.billing_party_link_answer(l, true);
  end if;
  if not exists (select 1 from public.billing_parties b where b.member_id = p_member_id and b.workspace_id = p_workspace_id) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  if p_target_workspace_id is null or p_target_workspace_id = p_workspace_id
     or not exists (select 1 from public.workspaces w where w.id = p_target_workspace_id) then
    raise exception 'a billing customer is linked to another business that exists' using errcode = 'DKU06';
  end if;
  -- a live link of this customer to this business is the answer: asked twice, it is asked once
  select * into l from public.billing_party_links
   where member_id = p_member_id and target_workspace_id = p_target_workspace_id and state in ('requested', 'confirmed');
  if l.id is not null then
    return public.billing_party_link_answer(l, true);
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, request_id, requested_by)
  values (p_workspace_id, p_member_id, p_target_workspace_id, p_request_id, v_me)
  returning * into l;
  return public.billing_party_link_answer(l, false);
end;
$function$
