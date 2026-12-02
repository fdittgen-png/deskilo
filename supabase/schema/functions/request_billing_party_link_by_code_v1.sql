-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_billing_party_link_by_code_v1(p_workspace_id uuid, p_member_id uuid, p_code text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l public.billing_party_links;
  c public.billing_party_link_codes;
  v_me uuid;
  v_hash text := public.billing_party_link_code_hash(p_code);
begin
  v_me := public.command_actor(p_workspace_id, 'manageBillingCustomers', null,
                               'only someone who manages the billing customers asks for a link');
  if p_request_id is null then
    raise exception 'a link request names its request id' using errcode = 'DKU07';
  end if;
  -- a replay: the link this request made, asked with this code
  select * into l from public.billing_party_links where workspace_id = p_workspace_id and request_id = p_request_id;
  if l.id is not null then
    if l.member_id <> p_member_id or not exists (
         select 1 from public.billing_party_link_codes k where k.link_id = l.id and k.code_hash = v_hash) then
      raise exception 'this request id was used for another link' using errcode = 'DKU07';
    end if;
    return public.billing_party_link_answer(l, true);
  end if;
  if not exists (select 1 from public.billing_parties b where b.member_id = p_member_id and b.workspace_id = p_workspace_id) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  select * into c from public.billing_party_link_codes where code_hash = v_hash for update;
  if c.id is null or c.revoked_at is not null or c.used_at is not null or c.expires_at <= now()
     or c.workspace_id = p_workspace_id then
    raise exception 'a billing customer is linked to another business that exists' using errcode = 'DKU06';
  end if;
  -- a live link of this customer to this business is the answer: asked twice, it is asked once
  select * into l from public.billing_party_links
   where member_id = p_member_id and target_workspace_id = c.workspace_id and state in ('requested', 'confirmed');
  if l.id is not null then
    return public.billing_party_link_answer(l, true);
  end if;
  insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, request_id, requested_by)
  values (p_workspace_id, p_member_id, c.workspace_id, p_request_id, v_me)
  returning * into l;
  update public.billing_party_link_codes set used_at = now(), link_id = l.id where id = c.id;
  return public.billing_party_link_answer(l, false);
end;
$function$
