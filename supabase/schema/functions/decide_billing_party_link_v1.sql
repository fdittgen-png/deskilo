-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decide_billing_party_link_v1(p_link_id uuid, p_accept boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l public.billing_party_links;
  v_me uuid;
begin
  -- the business deciding is the link's, so the actor is checked against it below (is_admin_of answers false
  -- without a signed-in user); a delegated assistant session never decides
  if public.mcp_is_delegated() then
    raise exception 'only an admin of the business asked decides a link' using errcode = 'DKN01';
  end if;
  select * into l from public.billing_party_links where id = p_link_id for update;
  -- a link the caller may not decide is unknown to it: its existence is not told
  if l.id is null or not public.is_admin_of(l.target_workspace_id) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  if p_accept is null then
    raise exception 'a decision confirms or refuses' using errcode = 'DKU07';
  end if;
  if l.state <> 'requested' then
    if (l.state = 'confirmed' and p_accept) or (l.state = 'refused' and not p_accept) then
      return public.billing_party_link_answer(l, true);
    end if;
    raise exception 'already decided' using errcode = 'DKD01';
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = l.target_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  update public.billing_party_links
     set state = case when p_accept then 'confirmed' else 'refused' end, decided_at = now()
   where id = l.id
  returning * into l;
  insert into public.billing_party_link_decisions (link_id, workspace_id, decided_by)
  values (l.id, l.target_workspace_id, v_me)
  on conflict (link_id) do update set decided_by = excluded.decided_by;
  return public.billing_party_link_answer(l, false);
end;
$function$
