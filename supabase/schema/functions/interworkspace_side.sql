-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_side(p_order interworkspace_orders, p_side text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_runs boolean := public.interworkspace_tells(p_order);
  v_state text := p_order.sync_state;
  v_reason text := p_order.sync_reason;
  v_detail jsonb := p_order.sync_detail;
  v_theirs jsonb;
  s record;
  m record;
  t record;
begin
  if p_order.state not in ('linked', 'ended') or p_order.answered_at is null then
    return jsonb_build_object('sync_state', p_order.sync_state);
  end if;
  select * into m from public.interworkspace_firm(p_order, p_side);
  if v_runs then
    select * into s from public.interworkspace_sync(p_order);
    -- the reason an agreed change was not written is kept while the two still differ
    if s.state <> 'diverged' or v_state <> 'diverged' or v_reason = '' then
      v_reason := s.reason;
      v_detail := '{}';
    end if;
    v_state := s.state;
    select * into t from public.interworkspace_firm(p_order, case p_side when 'seller' then 'buyer' else 'seller' end);
    if t.state = 'draft' then t.terms := null; end if;
    v_theirs := jsonb_build_object('state', t.state, 'digest', public.interworkspace_seen(t.state, t.terms),
      'terms', public.interworkspace_matched(p_order.line_matches, case p_side when 'seller' then 'buyer' else 'seller' end, t.terms, m.terms));
  end if;
  return jsonb_strip_nulls(jsonb_build_object('sync_state', v_state, 'sync_reason', nullif(v_reason, ''),
      'sync_detail', case when p_side = 'buyer' and v_detail <> '{}' then v_detail end,
      'automatic', case when p_order.automatic and p_side = case p_order.origin when 'purchase_order' then 'seller' else 'buyer' end then true end,
      'mine', jsonb_build_object('state', m.state, 'terms', m.terms), 'theirs', v_theirs,
      'shipment', case when p_side = 'buyer' then public.interworkspace_shipment(p_order) end))
    || jsonb_build_object('changes', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', c.id, 'number', c.number, 'side', c.side, 'kind', c.kind,
          'made_at', c.made_at, 'reason', nullif(c.reason, ''), 'agreed_at', c.agreed_at, 'automatic', case when c.automatic and c.side <> p_side then true end,
          'can_answer', v_runs and c.side <> p_side, 'limits', case when c.side <> p_side then c.limits end,
          'terms', case when c.kind = 'revise' then case when c.side = p_side then c.payload else public.interworkspace_matched(p_order.line_matches, c.side, c.payload, m.terms) end end)) order by public.interworkspace_change_moment(c, p_order), c.side), '[]')
        from public.interworkspace_changes c where c.order_id = p_order.id and c.state = 'pending'),
      'answered', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('number', c.number, 'side', c.side, 'kind', c.kind, 'state', c.state,
          'refusal', nullif(c.refusal, ''), 'reason', nullif(c.answer_reason, ''), 'answered_at', c.answered_at,
          'automatic', case when c.automatic and c.state = 'applied' and c.side <> p_side then true end,
          'limits', case when c.automatic and c.state = 'applied' and c.side <> p_side then c.limits end)) order by c.side), '[]')
        from (select distinct on (x.side) x.* from public.interworkspace_changes x where x.order_id = p_order.id and x.state in ('applied', 'refused') order by x.side, x.number desc) c));
end;
$function$
