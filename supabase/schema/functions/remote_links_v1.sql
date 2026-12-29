-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_links_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sides text[] := array(select s.side from (values ('buyer', 'managePurchases'), ('seller', 'manageBillingCustomers')) s(side, right_key)
                           where public.is_member_of(p_workspace_id) and public.has_permission(p_workspace_id, s.right_key));
begin
  if public.mcp_is_delegated() or cardinality(v_sides) = 0 then
    raise exception 'not allowed to read the links' using errcode = 'DKN01';
  end if;
  return jsonb_build_object(
    'available', public.feature_effective(p_workspace_id, 'businessesOnOtherServers') and public.instance_own_origin() is not null
                 and cardinality(public.instance_linked_servers()) > 0,
    'may_agree', public.is_admin_of(p_workspace_id),
    'invitations', coalesce((select jsonb_agg(jsonb_build_object('link_id', i.link_id, 'renews', i.generation > 1, 'side', i.side, 'party_id', coalesce(i.supplier_id, i.member_id),
                                                                 'expires_at', i.expires_at) order by i.expires_at, i.id)
       from public.remote_link_invitations i
      where i.workspace_id = p_workspace_id and i.side = any (v_sides) and i.used_at is null and i.revoked_at is null and i.expires_at > now()), '[]'),
    'links', coalesce((select jsonb_agg(jsonb_build_object('link_id', l.link_id, 'side', l.side, 'party_id', coalesce(l.supplier_id, l.member_id),
              'state', l.state, 'server', l.peer_origin, 'name', l.peer_name, 'country', l.peer_country, 'tax_number', l.peer_tax_number,
              'environment', l.peer_environment, 'agreed_by', l.agreed_by, 'agreed_at', l.agreed_at, 'active_at', l.active_at,
              'ended_at', l.ended_at, 'ended_by_us', l.ended_by_us, 'attention', l.attention, 'attention_at', l.attention_at, 'moved_to', l.moved_to, 'moved_said_at', l.moved_said_at,
              -- it came with a move, or its keys went with one: both agree again
              'needs_invitation', l.active_at is not null and l.ended_at is null and l.out_secret_id is null,
              'seen', case when l.state = 'waiting_us' then (select public.remote_link_seen(h) from public.remote_link_handshakes h where h.link_id = l.link_id) end,
              -- new keys under way; what the other business says of itself now counts only once this side agreed
              'renewal', (select jsonb_build_object('state', case when h.inviting then 'waiting_us' else 'waiting_them' end,
                 'seen', case when h.inviting then public.remote_link_seen(h) end, 'server', h.peer_origin,
                 'server_changed', h.peer_origin <> l.peer_origin or (h.peer_card ->> 'installation_id')::uuid <> l.peer_installation_id,
                 'name', h.peer_card ->> 'name', 'country', h.peer_card ->> 'country', 'tax_number', h.peer_card ->> 'tax_number')
                 from public.remote_link_handshakes h where h.link_id = l.link_id and l.active_at is not null and l.ended_at is null
                  and (not h.inviting or h.generation > l.generation)),
              'undelivered', (select count(*) from public.business_outbox o where o.link_id = l.link_id and o.state in ('pending', 'sending')))
              order by l.created_datetime, l.link_id)
       from public.remote_business_links l where l.workspace_id = p_workspace_id and l.side = any (v_sides)), '[]'));
end;
$function$
