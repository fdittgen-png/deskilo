-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_invite_v1(p_workspace_id uuid, p_side text, p_party_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.remote_link_actor(p_workspace_id, p_side, false);
  v_ticket text := encode(extensions.gen_random_bytes(32), 'hex');
  i public.remote_link_invitations;
begin
  if p_request_id is null then
    raise exception 'an invitation names its request id' using errcode = 'DKU07';
  end if;
  select * into i from public.remote_link_invitations where workspace_id = p_workspace_id and request_id = p_request_id;
  if i.id is not null then
    return jsonb_build_object('link_id', i.id, 'link_text', null, 'expires_at', i.expires_at, 'replayed', true);
  end if;
  if public.instance_own_origin() is null then
    perform public.refuse('DKR13', null, 'this server does not know its own address');
  elsif cardinality(public.instance_linked_servers()) = 0 then
    perform public.refuse('DKR06', null, 'this server connects with no other');
  end if;
  perform public.remote_link_party_free(p_workspace_id, p_side, p_party_id);
  insert into public.trade_businesses (workspace_id) values (p_workspace_id) on conflict do nothing;
  update public.remote_link_invitations set revoked_at = now(), ticket_secret_id = null
   where workspace_id = p_workspace_id and p_party_id in (supplier_id, member_id) and used_at is null and revoked_at is null;
  insert into public.remote_link_invitations (workspace_id, side, supplier_id, member_id, request_id, created_by, ticket_secret_id, expires_at)
  values (p_workspace_id, p_side, case p_side when 'buyer' then p_party_id end, case p_side when 'seller' then p_party_id end,
          p_request_id, v_me, public.remote_link_secret_put(v_ticket),
          now() + make_interval(days => (public.setting_value(null, 'instance.link_invitation_days') #>> '{}')::integer))
  returning * into i;
  return jsonb_build_object('link_id', i.id, 'expires_at', i.expires_at, 'replayed', false, 'link_text',
    format('deskilo://connect?server=%s&link=%s#%s', substr(public.instance_own_origin(), 9), i.id, v_ticket));
end;
$function$
