-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_side(p_order interworkspace_orders, p_side text, p_stands boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_sync record;
  v_kept boolean;
  m record;
  t record;
begin
  if p_order.state not in ('linked', 'ended') or p_order.answered_at is null then
    return jsonb_build_object('sync_state', p_order.sync_state);
  end if;
  select * into v_sync from public.interworkspace_sync(p_order);
  v_kept := v_sync.state = 'diverged' and p_order.sync_state = 'diverged' and p_order.sync_reason <> '';
  select * into m from public.interworkspace_firm(p_order, p_side);
  select * into t from public.interworkspace_firm(p_order, case p_side when 'seller' then 'buyer' else 'seller' end);
  if t.state = 'draft' then t.terms := null; end if;
  return jsonb_strip_nulls(jsonb_build_object('sync_state', v_sync.state, 'sync_reason', case when v_kept then p_order.sync_reason else nullif(v_sync.reason, '') end,
      'sync_detail', case when v_kept and p_side = 'buyer' and p_order.sync_detail <> '{}' then p_order.sync_detail end,
      'mine', jsonb_build_object('state', m.state, 'terms', m.terms),
      'theirs', jsonb_build_object('state', t.state, 'digest', public.interworkspace_seen(t.state, t.terms),
        'terms', public.interworkspace_matched(p_order.line_matches, case p_side when 'seller' then 'buyer' else 'seller' end, t.terms, m.terms))))
    || jsonb_build_object('changes', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', c.id, 'number', c.number, 'side', c.side, 'kind', c.kind,
          'made_at', c.made_at, 'reason', nullif(c.reason, ''), 'agreed_at', c.agreed_at, 'can_answer', p_stands and c.side <> p_side,
          'terms', case when c.kind = 'revise' then case when c.side = p_side then c.payload else public.interworkspace_matched(p_order.line_matches, c.side, c.payload, m.terms) end end)) order by c.made_at, c.side), '[]')
        from public.interworkspace_changes c where c.order_id = p_order.id and c.state = 'pending'),
      'answered', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('number', c.number, 'side', c.side, 'kind', c.kind, 'state', c.state,
          'refusal', nullif(c.refusal, ''), 'reason', nullif(c.answer_reason, ''), 'answered_at', c.answered_at)) order by c.side), '[]')
        from (select distinct on (x.side) x.* from public.interworkspace_changes x where x.order_id = p_order.id and x.state in ('applied', 'refused') order by x.side, x.number desc) c));
end;
$function$
