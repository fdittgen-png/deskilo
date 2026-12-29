-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (four inner functions; remote_orders_v1 gets a third parameter with a default; three functions restated. An app of the last
--  release reads count and since of other_servers as before, and the same list of orders with every waiting one in it)
--
-- What Me counts of businesses on other servers can be opened by the person who sees the count.
--
--   * remote_link_sides and remote_order_sides say, once, whose connections and whose orders a person reads: the lists ask
--     them, and so does the count.
--   * remote_waiting counts one business in three parts: agree, messages and orders. Each part is there for who may act on it.
--   * remote_orders_v1 lists every order that waits, the oldest first; the limit of a hundred counts for the others. With
--     p_documents it answers for these documents, however old their orders are.

-- Whose connections with businesses on other servers the signed-in person reads and manages: those of the suppliers
-- (buyer), of the customers (seller), both or none.
create function public.remote_link_sides(p_workspace_id uuid)
returns text[] language sql stable security definer set search_path to '' as $function$
  select array(select s.side from (values ('buyer', 'managePurchases'), ('seller', 'manageBillingCustomers')) s(side, right_key)
                where public.is_member_of(p_workspace_id) and public.has_permission(p_workspace_id, s.right_key))
$function$;
revoke execute on function public.remote_link_sides(uuid) from public, anon, authenticated;

-- Whose orders with businesses on other servers the signed-in person reads and answers: those to suppliers (buyer), those
-- from customers (seller), both or none.
create function public.remote_order_sides(p_workspace_id uuid)
returns text[] language sql stable security definer set search_path to '' as $function$
  select array(select s.side from (values ('buyer', 'managePurchases'), ('seller', 'issueInvoices')) s(side, right_key)
                where public.is_member_of(p_workspace_id) and public.has_permission(p_workspace_id, s.right_key))
$function$;
revoke execute on function public.remote_order_sides(uuid) from public, anon, authenticated;

-- Since when an order with another server waits for this business, to be answered or to be looked at; null when it does not.
create function public.remote_order_waits_since(o public.remote_orders)
returns timestamptz language sql immutable set search_path to '' as $function$
  select case when o.state = 'open' then o.created_datetime when o.state = 'check' and o.seen_at is null then o.acted_at end
$function$;
revoke execute on function public.remote_order_waits_since(public.remote_orders) from public, anon, authenticated;

create or replace function public.remote_orders_waiting(p_link_id uuid)
returns setof timestamptz language sql stable security definer set search_path to '' as $function$
  select public.remote_order_waits_since(o) from public.remote_orders o
   where o.link_id = p_link_id and public.remote_order_waits_since(o) is not null
$function$;
revoke execute on function public.remote_orders_waiting(uuid) from public, anon, authenticated;

-- What waits in one business for the signed-in person of its connections and orders with other servers. Beside the sum, one
-- part for each thing the person may act on: agree (a connection, new keys, an invitation to make), messages (one that did
-- not arrive, a business that moved) and orders. A part names its side when it has only one, and its record (the supplier or
-- the customer, the document of an order) when it is about one.
create function public.remote_waiting(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare
  v_links text[];
  v_orders text[];
  v_agrees boolean;
begin
  if not public.feature_effective(p_workspace_id, 'businessesOnOtherServers') then
    return '{"count": 0}'::jsonb;
  end if;
  v_links := public.remote_link_sides(p_workspace_id);
  v_orders := public.remote_order_sides(p_workspace_id);
  v_agrees := public.is_admin_of(p_workspace_id) and cardinality(v_links) > 0;
  return (
    with waits as materialized (
      select w.part, l.side, coalesce(l.supplier_id, l.member_id) as record, w.since
        from public.remote_business_links l
        left join public.remote_link_handshakes h on h.link_id = l.link_id and h.inviting and l.active_at is not null
             and h.generation > l.generation
       cross join lateral (values ('messages', l.attention is not null and l.moved_to is null, l.attention_at),
                                  -- until this side has opened the new invitation
                                  ('messages', l.moved_to is not null and h.link_id is null and not exists (
                                     select 1 from public.remote_link_handshakes n where n.link_id = l.link_id and not n.inviting), l.moved_said_at),
                                  -- until the invitation is made
                                  ('agree', v_agrees and public.remote_link_needs_invitation(l) and h.link_id is null and not exists (
                                     select 1 from public.remote_link_invitations i where i.link_id = l.link_id and i.used_at is null and i.revoked_at is null
                                        and i.expires_at > now()), l.created_datetime),
                                  ('agree', v_agrees and l.state = 'waiting_us' and l.active_at is null, l.created_datetime),
                                  ('agree', v_agrees and h.link_id is not null, null)) w(part, waits, since)
       where l.workspace_id = p_workspace_id and l.ended_at is null and l.side = any (v_links) and w.waits
      union all
      select 'orders', o.side, coalesce(o.purchase_order_id, o.sales_order_id), public.remote_order_waits_since(o)
        from public.remote_orders o
       where o.workspace_id = p_workspace_id and o.side = any (v_orders) and public.remote_order_waits_since(o) is not null)
    select jsonb_build_object('count', (select count(*) from waits), 'since', (select min(w.since) from waits w))
           || coalesce(jsonb_object_agg(p.part, p.said), '{}'::jsonb)
      from (select k.part, jsonb_strip_nulls(jsonb_build_object('count', count(w.part), 'since', min(w.since),
                     'side', case when count(distinct w.side) = 1 then min(w.side) end,
                     'record', case when count(distinct w.record) = 1 and count(w.record) = count(w.part) then min(w.record::text) end)) as said
              from (values ('agree', v_agrees), ('messages', cardinality(v_links) > 0), ('orders', cardinality(v_orders) > 0)) k(part, mine)
              left join waits w on w.part = k.part
             where k.mine group by k.part) p);
end;
$function$;
revoke execute on function public.remote_waiting(uuid) from public, anon, authenticated;

-- The orders with businesses on other servers that this person reads: every one that waits for this business, the longest
-- first, then the last hundred of the others. With p_document_id those of one document, and with p_documents (at most two
-- hundred) those of the documents a list shows, newest first.
drop function if exists public.remote_orders_v1(uuid, uuid);
create function public.remote_orders_v1(p_workspace_id uuid, p_document_id uuid default null, p_documents uuid[] default null)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_sides text[] := public.remote_order_sides(p_workspace_id);
begin
  if public.mcp_is_delegated() or cardinality(v_sides) = 0 then
    raise exception 'not allowed to read the orders with other servers' using errcode = 'DKN01';
  elsif cardinality(p_documents) > 200 then
    raise exception 'the orders of at most 200 documents are read at once' using errcode = 'DKU07';
  end if;
  if p_document_id is not null or p_documents is not null then
    return coalesce((select jsonb_agg(public.remote_order_json(o) order by o.created_datetime desc, o.id)
      from public.remote_orders o where o.workspace_id = p_workspace_id and o.side = any (v_sides)
       and (p_document_id is null or p_document_id in (o.purchase_order_id, o.sales_order_id))
       and (p_documents is null or o.purchase_order_id = any (p_documents) or o.sales_order_id = any (p_documents))), '[]');
  end if;
  return coalesce((select jsonb_agg(public.remote_order_json(x.o) order by x.since, (x.o).created_datetime desc, (x.o).id)
    from (select o, public.remote_order_waits_since(o) as since,
                 row_number() over (partition by public.remote_order_waits_since(o) is null order by o.created_datetime desc, o.id) as place
            from public.remote_orders o where o.workspace_id = p_workspace_id and o.side = any (v_sides)) x
   where x.since is not null or x.place <= 100), '[]');
end;
$function$;
revoke execute on function public.remote_orders_v1(uuid, uuid, uuid[]) from public, anon;
grant execute on function public.remote_orders_v1(uuid, uuid, uuid[]) to authenticated;

CREATE OR REPLACE FUNCTION public.remote_links_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sides text[] := public.remote_link_sides(p_workspace_id);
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
              'needs_invitation', public.remote_link_needs_invitation(l),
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
$function$;
revoke execute on function public.remote_links_v1(uuid) from public, anon;

-- restates 1492: 5 of 151 lines change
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

  -- the connections and the orders with businesses on other servers: what this person can open of them, by its three parts
  begin
    select coalesce(jsonb_object_agg(me.workspace_id, public.remote_waiting(me.workspace_id)), '{}'::jsonb) into v_servers
      from public.members me
     where me.user_id = auth.uid() and me.status = 'active';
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
             cardinality(public.remote_link_sides(me.workspace_id) || public.remote_order_sides(me.workspace_id)) > 0 as servers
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
$function$;
revoke execute on function public.my_waiting_v1() from public, anon;

select public.set_deskilo_schema_version(1522);
