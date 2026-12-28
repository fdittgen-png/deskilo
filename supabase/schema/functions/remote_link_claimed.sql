-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_claimed(p_link_id uuid, p_source uuid, p_body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  i public.remote_link_invitations;
  l public.remote_business_links;
  v_problem text;
  v_ticket text;
  v_claims boolean := p_body ->> 'kind' = 'link.claim';
begin
  select * into i from public.remote_link_invitations where id = p_link_id for update;
  v_problem := case
    when p_body ->> 'kind' not in ('link.open', 'link.claim') then 'unknown_kind'
    when i.used_at is not null or i.ticket_secret_id is null then 'invitation_used'
    when i.expires_at <= now() then 'invitation_expired'
    when not public.feature_effective(i.workspace_id, 'businessesOnOtherServers') then 'not_available'
    when p_source is distinct from case when pg_input_is_valid(coalesce(p_body #>> '{card,installation_id}', ''), 'uuid')
                                        then (p_body #>> '{card,installation_id}')::uuid end then 'malformed'
    else public.remote_link_card_problem(i.workspace_id, p_body -> 'card', v_claims) end;
  if v_problem is null and v_claims then
    v_problem := case when coalesce(p_body ->> 'nonce', '') !~ '^[0-9a-f]{64}$' then 'malformed'
      when p_body ->> 'side' is distinct from case i.side when 'buyer' then 'seller' else 'buyer' end then 'wrong_side'
      when exists (select 1 from public.remote_business_links k where k.workspace_id = i.workspace_id and k.state <> 'ended'
                      and coalesce(i.supplier_id, i.member_id) in (k.supplier_id, k.member_id)) then 'party_linked' end;
  end if;
  if v_problem is not null then
    return jsonb_build_object('outcome', v_problem);
  elsif not v_claims then
    return jsonb_build_object('outcome', 'applied', 'answer', jsonb_build_object('side', i.side, 'card', public.remote_link_card(i.workspace_id)));
  end if;
  select s.decrypted_secret into v_ticket from vault.decrypted_secrets s where s.id = i.ticket_secret_id;
  insert into public.remote_business_links (link_id, workspace_id, inviting, side, supplier_id, member_id, state, peer_origin, own_nonce, claim_secret_id)
  values (i.id, i.workspace_id, true, i.side, i.supplier_id, i.member_id, 'waiting_us', p_body #>> '{card,origin}',
          encode(extensions.gen_random_bytes(32), 'hex'),
          public.remote_link_secret_put(public.remote_link_key(v_ticket, 'deskilo-claim-v1|' || i.id)))
  returning * into l;
  perform public.remote_link_peer_put(l.link_id, p_body -> 'card');
  perform public.remote_link_keys_put(l.link_id, v_ticket, p_body ->> 'nonce');
  update public.remote_link_invitations set used_at = now(), ticket_secret_id = null where id = i.id;
  return jsonb_build_object('outcome', 'applied', 'answer',
    jsonb_build_object('nonce', l.own_nonce, 'side', i.side, 'card', public.remote_link_card(i.workspace_id)));
end;
$function$
