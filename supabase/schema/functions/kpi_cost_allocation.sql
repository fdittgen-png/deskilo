-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_cost_allocation(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_currency text; v_tz text; v_now_month text;
  v_start date; v_cut date;
  v_total bigint; v_direct bigint; v_shared bigint; v_conflicts int; v_mixed boolean;
  v_resources jsonb; v_rules jsonb;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.kpi_readable(p_workspace_id, 'finance.cost_allocation') then
    raise exception 'not allowed to read the cost allocation of this workspace'
      using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchaseAnalytics') then
    raise exception 'the purchase figures are not enabled for this workspace'
      using errcode = '42501';
  end if;
  if p_from is null or p_to is null
     or p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
     or p_from > p_to
     or to_date(p_to, 'YYYY-MM') > to_date(p_from, 'YYYY-MM') + interval '23 months' then
    raise exception 'the KPI months must be YYYY-MM, from <= to, at most 24 months'
      using errcode = '22023';
  end if;
  select w.currency_code, coalesce(nullif(w.timezone, ''), 'UTC') into v_currency, v_tz
    from public.workspaces w where w.id = p_workspace_id;
  if v_currency is null or btrim(v_currency) = '' then
    raise exception 'the workspace has no currency' using errcode = '22023';
  end if;
  v_now_month := to_char(now() at time zone v_tz, 'YYYY-MM');
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + interval '1 month')::date - 1;

  with lines as (
    -- 0529's cost of an operating line, by the document's date.
    select l.id, d.category, d.currency, coalesce(d.original_date, d.received_on) as dated,
           (case when d.kind = 'credit_note' then -1 else 1 end)
           * (case when l.net_cents is null then l.gross_cents
                   when l.nonrecoverable_tax_cents is null then l.net_cents + l.tax_cents
                   else l.net_cents + l.nonrecoverable_tax_cents end) as cost
      from public.purchase_lines l
      join public.purchase_documents d on d.id = l.purchase_id and d.workspace_id = l.workspace_id
     where l.workspace_id = p_workspace_id and d.state = 'approved'
       and d.kind in ('bill', 'credit_note', 'member_receipt')
       and l.recognition_kind = 'operating'
       and coalesce(d.original_date, d.received_on) between v_start and v_cut
  ), governing as (
    -- For each line and rule: the rule's highest revision in force that day.
    select distinct on (ln.id, r.rule_id) ln.id as line_id, r.*
      from lines ln
      join public.bi_cost_allocation_rules r
        on r.workspace_id = p_workspace_id
       and ln.dated >= r.effective_from and (r.effective_to is null or ln.dated <= r.effective_to)
       and (r.purchase_line_id = ln.id or (r.purchase_line_id is null and r.category = ln.category))
     order by ln.id, r.rule_id, r.revision desc
  ), live as (
    select * from governing g where not g.retired
  ), chosen as (
    -- A line rule beats a category rule; two rules of the same reach conflict.
    select ln.id, ln.cost,
           (select count(*) from live g where g.line_id = ln.id
             and (g.purchase_line_id is not null) = exists (
               select 1 from live g2 where g2.line_id = ln.id and g2.purchase_line_id is not null)) as claims,
           (select g.id from live g where g.line_id = ln.id
             order by (g.purchase_line_id is null), g.rule_id limit 1) as rule_row
      from lines ln
  ), groups as (
    select c.rule_row, sum(c.cost)::bigint as amount
      from chosen c where c.claims = 1
     group by c.rule_row
  ), weights as (
    select gr.rule_row, gr.amount, r.rule_id, r.revision, r.basis,
           w ->> 'resource_kind' as kind, w ->> 'resource_id' as resource_id, (w ->> 'weight')::bigint as weight,
           (sum((w ->> 'weight')::bigint) over (partition by gr.rule_row))::bigint as total_weight,
           count(*) filter (where (w ->> 'weight')::bigint > 0) over (partition by gr.rule_row) as positive
      from groups gr
      join public.bi_cost_allocation_rules r on r.id = gr.rule_row
      cross join lateral jsonb_array_elements(r.weights) w
  ), parts as (
    select wt.*, abs(wt.amount) * wt.weight / wt.total_weight as floor_part,
           abs(wt.amount) * wt.weight % wt.total_weight as remainder
      from weights wt where wt.total_weight > 0
  ), ranked as (
    select p.*, row_number() over (partition by p.rule_row
                                   order by p.remainder desc, p.kind, p.resource_id) as rank,
           abs(p.amount) - (sum(p.floor_part) over (partition by p.rule_row))::bigint as units_left
      from parts p
  ), shares as (
    select rk.rule_row, rk.rule_id, rk.revision, rk.basis, rk.amount, rk.positive, rk.kind, rk.resource_id,
           (case when rk.amount < 0 then -1 else 1 end)
             * (rk.floor_part + case when rk.rank <= rk.units_left then 1 else 0 end) as minor
      from ranked rk
  )
  select coalesce((select sum(cost) from lines), 0),
         coalesce((select sum(s.minor) from shares s where s.positive = 1), 0),
         coalesce((select sum(s.minor) from shares s where s.positive > 1), 0),
         (select count(*) from chosen c where c.claims > 1),
         coalesce((select bool_or(upper(currency) <> upper(v_currency)) from lines), false),
         coalesce((select jsonb_agg(jsonb_build_object(
             'resource_kind', x.kind, 'resource_id', x.resource_id,
             'name', coalesce((select lv.name from public.levels lv where x.kind = 'level' and lv.id::text = x.resource_id),
                              (select o.name from public.offices o where x.kind = 'office' and o.id::text = x.resource_id),
                              (select d.name from public.desks d where x.kind = 'desk' and d.id::text = x.resource_id),
                              (select st.name from public.seats st where x.kind = 'seat' and st.id::text = x.resource_id), ''),
             'allocated_minor', x.minor::text, 'rules', x.rules) order by x.kind, x.resource_id)
            from (select s.kind, s.resource_id, sum(s.minor) as minor,
                         jsonb_agg(distinct jsonb_build_object('rule_id', s.rule_id, 'revision', s.revision)) as rules
                    from shares s where s.minor <> 0
                   group by s.kind, s.resource_id) x), '[]'::jsonb),
         coalesce((select jsonb_agg(jsonb_build_object(
             'rule_id', y.rule_id, 'revision', y.revision, 'basis', y.basis,
             'cost_minor', y.amount::text, 'allocated', y.total_weight > 0)
             order by y.rule_id)
            from (select distinct gr.rule_row, r.rule_id, r.revision, r.basis, gr.amount,
                         (select coalesce(sum((w ->> 'weight')::bigint), 0)
                            from jsonb_array_elements(r.weights) w) as total_weight
                    from groups gr join public.bi_cost_allocation_rules r on r.id = gr.rule_row) y), '[]'::jsonb)
    into v_total, v_direct, v_shared, v_conflicts, v_mixed, v_resources, v_rules;

  if v_mixed then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'currency_mix'::text;
  end if;
  if p_to >= v_now_month then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;
  if v_conflicts > 0 then
    v_reasons := v_reasons || 'rule_conflict'::text;
  end if;
  if v_total - v_direct - v_shared <> 0 then
    v_reasons := v_reasons || 'unallocated'::text;
  end if;

  return jsonb_build_object(
    'kpi', 'finance.cost_allocation', 'version', 1,
    'from', p_from, 'to', p_to, 'timezone', v_tz,
    'currency', upper(v_currency),
    'operating_costs_minor', v_total::text,
    'direct_minor', v_direct::text,
    'shared_minor', v_shared::text,
    'unallocated_minor', (v_total - v_direct - v_shared)::text,
    'conflicting_lines', v_conflicts,
    'resources', v_resources,
    'rules', v_rules,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'computed_at', now());
end
$function$
