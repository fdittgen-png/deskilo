-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_split(p_workspace_id uuid, p_frozen_lines jsonb, p_draft_lines jsonb, p_amount bigint, p_taken jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_day date := public.workspace_today(p_workspace_id);
  v_lines jsonb;
  v_parts jsonb;
  v_left jsonb;
  v_taken jsonb;
  -- goods that name no rate are invoiced at the one of their item, and so is their deposit
  v_draft jsonb := (select jsonb_agg(case when d ->> 'supply' = 'goods' and nullif(d ->> 'vat_rate_id', '') is null
                                          then d || jsonb_build_object('vat_rate_id', public.draft_line_rate_id(p_workspace_id, d)) else d end order by o)
                      from jsonb_array_elements(p_draft_lines) with ordinality t (d, o));
begin
  select jsonb_agg(jsonb_build_object('l', x.l, 'rate', r.id, 'percent', x.percent, 'category', x.category,
           'kind', case when x.l #>> '{commercial,supply}' = 'goods' or public.invoice_charge_fact(r.d, v_draft) #>> '{charge,with}' = 'goods' then 'goods' else 'service' end,
           -- a line that is without VAT for another reason than its rate has no percentage of today
           'today', case when exists (select 1 from public.vat_rate_family(r.id) f where f.percent = x.percent)
                         then coalesce(public.vat_rate_percent_at(r.id, v_day), x.percent) else x.percent end) order by x.o)
    into v_lines
    from (select e.o, e.l, (e.l ->> 'vat_percent')::numeric as percent, coalesce(e.l ->> 'vat_category', '') as category
            from jsonb_array_elements(p_frozen_lines) with ordinality e (l, o)) x
   cross join lateral (
     select d.d, public.draft_line_rate_id(p_workspace_id, coalesce(d.d, '{}'::jsonb)) as id
       from (select (select d from jsonb_array_elements(v_draft) d where d ->> 'line_id' = x.l #>> '{commercial,line_id}' limit 1) as d) d) r;
  if not exists (select 1 from jsonb_array_elements(v_lines) l where (l ->> 'today')::numeric <> (l ->> 'percent')::numeric) then
    return public.quote_deposit_split_left(p_frozen_lines, v_draft, p_amount, p_taken);
  end if;

  select jsonb_agg(to_jsonb(g) order by g.first) into v_parts from (
    select min(o) as first, l ->> 'rate' as rate, l ->> 'kind' as kind, l #>> '{l,commercial,unit_price,basis}' as basis, (l ->> 'percent')::numeric as percent,
           l ->> 'category' as category, (l ->> 'today')::numeric as today, true as agreed, nullif(l #>> '{l,commercial,reservation_charge_id}', '') is not null as fixed,
           sum((l #>> '{l,commercial,amounts,gross_minor}')::bigint) as gross, jsonb_agg((l #>> '{l,commercial,amounts,net_minor}')::bigint) as nets
      from jsonb_array_elements(v_lines) with ordinality t (l, o) group by 2, 3, 4, 5, 6, 7, 9) g;
  v_left := public.deposit_shares(p_workspace_id, v_day, v_parts, p_taken) -> -1 -> 'left';
  select jsonb_agg(jsonb_build_object('percent', p -> 'percent', 'category', (p ->> 'category') || ' ' || (p ->> 'today'), 'for', p -> 'kind',
           'gross_minor', (p ->> 'gross')::bigint - round((p ->> 'gross')::numeric * coalesce((v_left ->> (no - 1)::int)::numeric, 1))::bigint))
    into v_taken from jsonb_array_elements(v_parts) with ordinality t (p, no);
  select jsonb_agg((l -> 'l') || jsonb_build_object('vat_category', (l ->> 'category') || ' ' || (l ->> 'today')) order by o)
    into v_lines from jsonb_array_elements(v_lines) with ordinality t (l, o);
  return (select coalesce(jsonb_agg(s || jsonb_build_object('category', split_part(s ->> 'category', ' ', 1)) order by o), '[]'::jsonb)
            from jsonb_array_elements(public.quote_deposit_split_left(v_lines, v_draft, p_amount, v_taken)) with ordinality t (s, o));
end
$function$
