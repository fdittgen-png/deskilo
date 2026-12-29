-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_waiting_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_requests jsonb;
  v_joins jsonb;
  v_links jsonb;
  v_invoices jsonb;
  v_orders jsonb;
  v_servers jsonb;
begin
  -- a personal read across businesses: no one, or an assistant acting for someone, reads nothing
  if auth.uid() is null then
    return '[]'::jsonb;
  end if;
  if public.mcp_is_delegated() then
    return '[]'::jsonb;
  end if;

  -- each kind is one statement over all the businesses; one that is refused leaves its variable null and the others stand
  begin
    -- reading a request depends on its type and on being one of its two people: asked once for each, not once per request
    with readable as materialized (
      select k.me, k.type, k.involved,
             public.event_readable_by(k.me, k.workspace_id, k.type, case when k.involved then k.me end, null) as yes
        from (select distinct m.id as me, m.workspace_id, e.type,
                     coalesce(m.id in (e.actor_member_id, e.subject_member_id), false) as involved
                from public.members m
                join public.events e on e.workspace_id = m.workspace_id and e.status = 'pending'
               where m.user_id = auth.uid() and m.status = 'active') k)
    select coalesce(jsonb_object_agg(x.ws, x.said) filter (where not x.joining), '{}'::jsonb),
           coalesce(jsonb_object_agg(x.ws, x.said) filter (where x.joining), '{}'::jsonb)
      into v_requests, v_joins
      from (select e.workspace_id as ws, e.type = 'member_join' as joining,
                   jsonb_build_object('count', count(*), 'since', min(e.created_at)) as said
              from public.members me
              join public.events e on e.workspace_id = me.workspace_id and e.status = 'pending'
              join readable r on r.me = me.id and r.type = e.type and r.yes
                   and r.involved = coalesce(me.id in (e.actor_member_id, e.subject_member_id), false)
             where me.user_id = auth.uid() and me.status = 'active'
               -- an older one is settled by sweep_pending_events the moment its business opens: nobody would find it there
               and e.created_at >= now() - make_interval(days => 7)
               and public.event_type_waits_for_decision(e.type) is true
               and not exists (select 1 from public.event_decisions d where d.event_id = e.id and d.member_id = me.id)
               and public.booking_event_visible(e.workspace_id, e.reservation_id)
               and (exists (select 1 from public.request_deciders(e) d where d.member_id = me.id)
                    or public.request_decided_alone(e, me.id)
                    -- the owner decides their own where the rule of the business lets them; what is about themselves not
                    -- where the rule asks one person after another, and never through an assistant
                    or (me.is_owner and e.actor_member_id = me.id
                        and coalesce((select vp.owner_may_self_validate
                                         and (e.subject_member_id <> me.id
                                              or (not coalesce(vp.sequential, false) and not public.mcp_is_delegated()))
                                        from public.effective_validation_policy(e.workspace_id, e.type) vp), false)))
             group by 1, 2) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_requests := null;
    v_joins := null;
  end;

  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_links
      from (select l.target_workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(l.requested_at)) as said
              from (select b.target_workspace_id, b.requested_at from public.billing_party_links b where b.state = 'requested'
                    union all
                    select p.target_workspace_id, p.requested_at from public.party_links p where p.state = 'requested') l
              join public.members me on me.workspace_id = l.target_workspace_id
             where me.user_id = auth.uid() and me.status = 'active'
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_links := null;
  end;

  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_invoices
      from (select i.workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(i.created_datetime)) as said
              from public.members me
              cross join lateral public.einvoice_inbox_rights(me.workspace_id) r
              join public.einvoice_inbox i on i.workspace_id = me.workspace_id and i.status = 'received'
                   and (i.origin = 'file' and r.files
                        or i.source_invoice_id is not null and r.linked and not exists (
                             select 1 from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
                              where s.workspace_id = i.workspace_id and s.source_kind = 'inbox' and s.source_id = i.id
                                and d.state in ('draft', 'pending')))
             where me.user_id = auth.uid() and me.status = 'active'
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_invoices := null;
  end;

  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_orders
      from (select me.workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(w.since)) as said
              from public.members me
              cross join lateral public.interworkspace_rights(me.workspace_id) r
              cross join lateral (
                select o.proposed_at as since from public.interworkspace_orders o
                 where o.state = 'proposed'
                   and (r.sells and o.workspace_id = me.workspace_id and o.origin = 'purchase_order'
                        or r.buys and o.buyer_workspace_id = me.workspace_id and o.origin <> 'purchase_order')
                   and public.interworkspace_stands(o) and public.interworkspace_current(o)
                union all
                -- a wish the seller took into its draft was answered
                select c.made_at from public.interworkspace_changes c join public.interworkspace_orders o on o.id = c.order_id
                 where c.state = 'pending' and c.agreed_at is null and o.state = 'linked'
                   and (r.sells and o.workspace_id = me.workspace_id and c.side = 'buyer'
                        or r.buys and o.buyer_workspace_id = me.workspace_id and c.side = 'seller')
                   and public.interworkspace_tells(o)) w
             where me.user_id = auth.uid() and me.status = 'active'
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_orders := null;
  end;

  -- connections with businesses on other servers: agree to one or to its new keys, or look at a message that did not arrive
  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_servers
      from (select me.workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(w.since)) as said
              from public.members me
              join public.remote_business_links l on l.workspace_id = me.workspace_id and (l.ended_at is null or exists (select 1 from public.remote_orders_waiting(l.link_id)))
              left join public.remote_link_handshakes h on h.link_id = l.link_id and h.inviting and l.active_at is not null
                   and h.generation > l.generation
              cross join lateral (values (l.attention is not null and l.ended_at is null and l.moved_to is null, l.attention_at),
                                         -- until this side has opened the new invitation
                                         (l.moved_to is not null and l.ended_at is null and h.link_id is null and not exists (
                                            select 1 from public.remote_link_handshakes n where n.link_id = l.link_id and not n.inviting), l.moved_said_at),
                                         -- until the invitation is made
                                         (public.remote_link_needs_invitation(l) and h.link_id is null and public.is_admin_of(l.workspace_id) and not exists (
                                            select 1 from public.remote_link_invitations i where i.link_id = l.link_id and i.used_at is null and i.revoked_at is null
                                               and i.expires_at > now()), l.created_datetime),
                                         (l.state = 'waiting_us' and l.active_at is null and public.is_admin_of(l.workspace_id), l.created_datetime),
                                         (h.link_id is not null and l.ended_at is null and public.is_admin_of(l.workspace_id), null)
                                 union all select true, r from public.remote_orders_waiting(l.link_id) r) w(waits, since)
             where me.user_id = auth.uid() and me.status = 'active' and w.waits
               and public.feature_effective(me.workspace_id, 'businessesOnOtherServers')
               and public.has_permission(me.workspace_id, case l.side when 'buyer' then 'managePurchases' else 'manageBillingCustomers' end)
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_servers := null;
  end;

  -- the rights decide here, once per business, what of the above leaves the server
  return coalesce((
    with b as materialized (
      select me.workspace_id as id,
             (me.is_admin or me.is_owner) and public.has_permission(me.workspace_id, 'manageMembers') as links,
             (select r.files or r.linked from public.einvoice_inbox_rights(me.workspace_id) r) as invoices,
             (select r.sells or r.buys from public.interworkspace_rights(me.workspace_id) r) as orders,
             public.has_permission(me.workspace_id, 'managePurchases') or public.has_permission(me.workspace_id, 'manageBillingCustomers') as servers
        from public.members me
       where me.user_id = auth.uid() and me.status = 'active')
    select jsonb_agg(jsonb_build_object('workspace_id', b.id, 'failed', (
               select coalesce(jsonb_agg(k.kind order by k.at), '[]'::jsonb)
                 from (values (1, 'requests', true, v_requests), (2, 'joins', true, v_joins),
                              (3, 'links', b.links, v_links), (4, 'invoices', b.invoices, v_invoices), (5, 'orders', b.orders, v_orders),
                              (6, 'other_servers', b.servers, v_servers)) k(at, kind, mine, read)
                where k.mine and k.read is null))
             || (select coalesce(jsonb_object_agg(k.kind, coalesce(k.read -> b.id::text, '{"count": 0}'::jsonb)), '{}'::jsonb)
                   from (values ('requests', true, v_requests), ('joins', true, v_joins),
                                ('links', b.links, v_links), ('invoices', b.invoices, v_invoices), ('orders', b.orders, v_orders),
                                ('other_servers', b.servers, v_servers)) k(kind, mine, read)
                  where k.mine and k.read is not null)
             order by b.id)
      from b), '[]'::jsonb);
end;
$function$
