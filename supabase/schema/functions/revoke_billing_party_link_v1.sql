-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_billing_party_link_v1(p_link_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  l public.billing_party_links;
  v_me uuid;
begin
  -- either side is the link's, so the actor is checked against it below; a delegated assistant session never ends one
  if public.mcp_is_delegated() then
    raise exception 'only either side of a link ends it' using errcode = 'DKN01';
  end if;
  select * into l from public.billing_party_links where id = p_link_id for update;
  if l.id is null or not (public.has_permission(l.workspace_id, 'manageBillingCustomers') or public.is_admin_of(l.target_workspace_id)) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  if l.state = 'revoked' then
    return public.billing_party_link_answer(l, true);
  end if;
  if l.state = 'refused' then
    raise exception 'already decided' using errcode = 'DKD01';
  end if;
  if public.has_permission(l.workspace_id, 'manageBillingCustomers') then
    -- the seller revokes: its own member is recorded on the link
    select m.id into v_me from public.members m
     where m.workspace_id = l.workspace_id and m.user_id = auth.uid() and m.status = 'active';
    update public.billing_party_links set state = 'revoked', revoked_by = v_me, revoked_at = now()
     where id = l.id
    returning * into l;
  else
    -- the business asked revokes: its member is recorded in its own table, never on the seller's row
    select m.id into v_me from public.members m
     where m.workspace_id = l.target_workspace_id and m.user_id = auth.uid() and m.status = 'active';
    update public.billing_party_links set state = 'revoked', revoked_at = now()
     where id = l.id
    returning * into l;
    insert into public.billing_party_link_decisions (link_id, workspace_id, revoked_by)
    values (l.id, l.target_workspace_id, v_me)
    on conflict (link_id) do update set revoked_by = excluded.revoked_by;
  end if;
  return public.billing_party_link_answer(l, false);
end;
$function$
