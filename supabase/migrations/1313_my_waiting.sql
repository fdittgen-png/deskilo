-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one reader is added; an app of the last release does not call it and shows what it showed)
--
-- What waits for a person in each of their businesses, so that the personal pages can say where without opening them.
-- my_waiting_v1() answers one row per business and side in which the caller's membership is active:
--   * requests: what others ask and the caller may read, may decide and has not decided, judged by event_readable_by,
--     request_deciders and request_decided_alone, the rules respond_to_event and "for whom a request waits" follow;
--   * joins: the people asking to join, by the same rules, said apart so that nobody is counted twice;
--   * links: the links other businesses asked of this one, for an administrator who may open the page that answers them
--     (manageMembers);
--   * invoices: the supplier invoices received and not looked at, for whoever may open their page (manageIntegrations) and
--     read them (viewFinances), where they are switched on.
-- Each is a count with the time the oldest began to wait, and nothing else: no name, no amount. A list the caller may not
-- open is absent. One whose read is refused is absent too and named in 'failed', so it is never taken for nothing. A call
-- that is cancelled or runs out of time gives no answer at all.
-- A paused membership, one that has ended and a delegated assistant read nothing.
--
-- my_businesses_summary_v1, the figures of the businesses I run, now ends in the same case too: it took a call that ran out
-- of time for one more business it could not read, and went on.

create or replace function public.my_waiting_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_requests jsonb;
  v_joins jsonb;
  v_links jsonb;
  v_invoices jsonb;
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
                    -- the owner decides what they did to somebody else where the rule of the business lets them
                    or (me.is_owner and e.actor_member_id = me.id and e.subject_member_id <> me.id
                        and coalesce((select vp.owner_may_self_validate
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
              join public.einvoice_inbox i on i.workspace_id = me.workspace_id and i.status = 'received'
             where me.user_id = auth.uid() and me.status = 'active'
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_invoices := null;
  end;

  -- the rights decide here, once per business, what of the above leaves the server
  return coalesce((
    with b as materialized (
      select me.workspace_id as id,
             (me.is_admin or me.is_owner) and public.has_permission(me.workspace_id, 'manageMembers') as links,
             public.feature_effective(me.workspace_id, 'invoicing')
               and public.feature_effective(me.workspace_id, 'einvoiceCustomerDelivery')
               and public.has_permission(me.workspace_id, 'manageIntegrations')
               and public.has_permission(me.workspace_id, 'viewFinances') as invoices
        from public.members me
       where me.user_id = auth.uid() and me.status = 'active')
    select jsonb_agg(jsonb_build_object('workspace_id', b.id, 'failed', (
               select coalesce(jsonb_agg(k.kind order by k.at), '[]'::jsonb)
                 from (values (1, 'requests', true, v_requests), (2, 'joins', true, v_joins),
                              (3, 'links', b.links, v_links), (4, 'invoices', b.invoices, v_invoices)) k(at, kind, mine, read)
                where k.mine and k.read is null))
             || (select coalesce(jsonb_object_agg(k.kind, coalesce(k.read -> b.id::text, '{"count": 0}'::jsonb)), '{}'::jsonb)
                   from (values ('requests', true, v_requests), ('joins', true, v_joins),
                                ('links', b.links, v_links), ('invoices', b.invoices, v_invoices)) k(kind, mine, read)
                  where k.mine and k.read is not null)
             order by b.id)
      from b), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.my_waiting_v1() from public, anon;
grant execute on function public.my_waiting_v1() to authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- a business whose figures are refused is still said as failed; a call that is cancelled ends
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.my_businesses_summary_v1()'::regprocedure),
    $o$ or sqlstate '57014' then$o$, $n$ then$n$);
  if v_def is null then
    raise exception 'my_businesses_summary_v1: its anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1313);
