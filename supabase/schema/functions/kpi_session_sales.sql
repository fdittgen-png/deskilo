-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_session_sales(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_cut text DEFAULT NULL::text, p_filter_by text DEFAULT NULL::text, p_filter_value text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_answer jsonb;
  v_currencies jsonb;
  v_open bigint;
  v_overlap boolean;
  v_reasons text[] := '{}';
begin
  perform public.require_session_sales(p_workspace_id, p_from, p_to, p_cut, p_filter_by, p_filter_value);
  v_answer := jsonb_build_object(
    'kpi', 'sessions.sales', 'version', 1, 'from', p_from, 'to', p_to,
    'timezone', (select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = p_workspace_id),
    'cut', p_cut, 'filter_by', p_filter_by, 'filter_value', p_filter_value, 'computed_at', public.business_now(p_workspace_id));
  if 'practitioner' in (coalesce(p_cut, ''), coalesce(p_filter_by, ''))
     and public.session_sale_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) then
    return v_answer || '{"currencies": [], "parts_overlap": false, "quality": ["unavailable"], "reasons": ["group_too_small"]}'::jsonb;
  end if;
  with f as materialized (
    select s.*, s.keys as cut_keys from public.session_sale_scope(p_workspace_id, p_from, p_to, p_cut, p_filter_by, p_filter_value) s
  ), parts as (
    select f.currency, k.key,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'invoiced'), 0) as invoiced,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'received'), 0) as received,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'value'), 0) as value
      from f cross join unnest(f.cut_keys) k(key) group by f.currency, k.key
  ), named as (
    select p.*, case p_cut
             when 'service' then (select v.name from public.services v where v.workspace_id = p_workspace_id and v.id::text = p.key)
             when 'room' then (select r.name from public.session_rooms r where r.workspace_id = p_workspace_id and r.id::text = p.key)
             when 'practitioner' then (select t.display_name from public.session_practitioners t where t.workspace_id = p_workspace_id and t.id::text = p.key)
           end as name from parts p
  ), rest as (
    -- the sales whose own document falls into the period: less their credits in it, less what the classes over by its end took
    select x.currency, sum(greatest(x.left_minor, 0)) as left_minor, bool_or(x.left_minor < 0) as short
      from (select f.currency, sum(f.amount_minor) - public.session_sale_used(p_workspace_id, f.sale, p_to) as left_minor
              from f where f.measure = 'invoiced' and f.kind <> 'membership' group by f.currency, f.sale having bool_or(f.own)) x
     group by x.currency
  ), whole as (
    select f.currency, coalesce(sum(f.amount_minor) filter (where f.measure = 'invoiced'), 0) as invoiced,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'received'), 0) as received,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'value'), 0) as value,
           coalesce(sum(f.amount_minor) filter (where f.measure = 'invoiced' and f.kind = 'membership'), 0) as membership
      from f group by f.currency
  )
  select coalesce(jsonb_agg(jsonb_build_object('currency', w.currency, 'invoiced_minor', w.invoiced, 'received_minor', w.received,
             'value_minor', w.value, 'not_used_minor', coalesce(r.left_minor, 0), 'not_allocated_minor', w.membership,
             'parts', (select coalesce(jsonb_agg(jsonb_build_object('key', n.key, 'name', coalesce(n.name, ''), 'invoiced_minor', n.invoiced,
                                                  'received_minor', n.received, 'value_minor', n.value)
                                        order by n.key = 'not_allocated', case when n.key ~ '^[0-9]{1,2}$' then n.key::int end, n.name nulls last, n.key), '[]'::jsonb)
                         from named n where n.currency = w.currency)) order by w.currency), '[]'::jsonb),
         (select count(*) from f where f.open) + count(*) filter (where r.short),
         p_cut is not distinct from 'practitioner' and exists (select 1 from f where cardinality(f.cut_keys) > 1)
    into v_currencies, v_open, v_overlap
    from whole w left join rest r on r.currency = w.currency;
  if v_open > 0 then
    v_reasons := v_reasons || 'worth_open'::text;
  end if;
  if p_to > public.business_now(p_workspace_id) then
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;
  return v_answer || jsonb_build_object('currencies', v_currencies, 'parts_overlap', v_overlap,
    'quality', case when v_currencies = '[]'::jsonb then '["not_applicable"]'::jsonb when cardinality(v_reasons) > 0 then '["partial"]'::jsonb else '[]'::jsonb end,
    'reasons', case when v_currencies = '[]'::jsonb then '["nothing_sold"]'::jsonb else to_jsonb(v_reasons) end);
end
$function$
