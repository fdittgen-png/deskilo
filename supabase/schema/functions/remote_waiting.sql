-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_waiting(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
