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
  v_resources jsonb; v_rules jsonb; v_sites jsonb; v_placed bigint;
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
  v_now_month := to_char(public.business_now(p_workspace_id) at time zone v_tz, 'YYYY-MM');
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + interval '1 month')::date - 1;

  with ls as materialized (
    select * from public.cost_allocation_line_shares(p_workspace_id, v_start, v_cut)
  )
  select coalesce((select sum(ls.cost) from ls where ls.line_first), 0),
         coalesce((select sum(ls.minor) from ls
                    where ls.outcome in ('placed', 'site') or (ls.outcome = 'rule' and ls.positive = 1)), 0),
         coalesce((select sum(ls.minor) from ls where ls.outcome = 'rule' and ls.positive > 1), 0),
         coalesce((select sum(ls.minor) from ls where ls.outcome in ('placed', 'site')), 0),
         (select count(*) from ls where ls.line_first and ls.outcome = 'conflict'),
         coalesce((select bool_or(upper(ls.currency) <> upper(v_currency)) from ls), false),
         coalesce((select jsonb_agg(jsonb_build_object(
             'resource_kind', x.kind, 'resource_id', x.rid,
             'name', coalesce((select lv.name from public.levels lv where x.kind = 'level' and lv.id::text = x.rid),
                              (select o.name from public.offices o where x.kind = 'office' and o.id::text = x.rid),
                              (select d.name from public.desks d where x.kind = 'desk' and d.id::text = x.rid),
                              (select st.name from public.seats st where x.kind = 'seat' and st.id::text = x.rid), ''),
             'allocated_minor', x.minor::text, 'placed_minor', x.placed::text, 'rules', x.rules)
             order by x.kind, x.rid)
            from (select ls.resource_kind as kind, ls.resource_id as rid, sum(ls.minor) as minor,
                         coalesce(sum(ls.minor) filter (where ls.outcome = 'placed'), 0) as placed,
                         coalesce(jsonb_agg(distinct jsonb_build_object('rule_id', ls.rule_id, 'revision', ls.revision))
                                    filter (where ls.rule_id is not null), '[]'::jsonb) as rules
                    from ls where ls.minor <> 0 and ls.outcome in ('rule', 'placed') and ls.resource_kind <> 'site'
                   group by ls.resource_kind, ls.resource_id) x), '[]'::jsonb),
         coalesce((select jsonb_agg(jsonb_build_object(
             'rule_id', y.rule_id, 'revision', y.revision, 'basis', y.basis,
             'cost_minor', y.amount::text, 'allocated', y.total_weight > 0)
             order by y.rule_id, y.revision)
            from (select ls.rule_row, ls.rule_id, ls.revision, ls.basis, ls.total_weight,
                         coalesce(sum(ls.cost) filter (where ls.line_first), 0) as amount
                    from ls where ls.outcome = 'rule'
                   group by ls.rule_row, ls.rule_id, ls.revision, ls.basis, ls.total_weight) y), '[]'::jsonb),
         coalesce((select jsonb_agg(jsonb_build_object(
             'site_id', z.site_id, 'name', coalesce(si.name, (select max(h.site_name) from public.level_sites h
                 where h.workspace_id = p_workspace_id and h.belongs_to = z.site_id), ''),
             'placed_minor', z.placed::text, 'resources_minor', z.received::text)
             order by z.site_id)
            from (select q.site_id,
                         coalesce(sum(q.minor) filter (where q.on_site), 0) as placed,
                         coalesce(sum(q.minor) filter (where not q.on_site), 0) as received
                    from (select case when ls.resource_kind = 'site' then ls.resource_id::uuid
                                      -- the day of the line: its document's, or its bank line's
                                      else (select p.id from public.place_path(p_workspace_id, ls.resource_kind,
                                              ls.resource_id::uuid, ls.dated) p where p.depth = 0) end as site_id,
                                 ls.resource_kind = 'site' as on_site, ls.minor
                            from ls where ls.minor <> 0 and ls.outcome in ('rule', 'placed', 'site')) q
                   where q.site_id is not null
                   group by q.site_id) z
            left join public.sites si on si.id = z.site_id and si.workspace_id = p_workspace_id), '[]'::jsonb)
    into v_total, v_direct, v_shared, v_placed, v_conflicts, v_mixed, v_resources, v_rules, v_sites;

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
    'kpi', 'finance.cost_allocation', 'version', 2,
    'from', p_from, 'to', p_to, 'timezone', v_tz,
    'currency', upper(v_currency),
    'operating_costs_minor', v_total::text,
    'direct_minor', v_direct::text,
    'shared_minor', v_shared::text,
    'placed_minor', v_placed::text,
    'unallocated_minor', (v_total - v_direct - v_shared)::text,
    'conflicting_lines', v_conflicts,
    'resources', v_resources,
    'rules', v_rules,
    'sites', v_sites,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'computed_at', public.business_now(p_workspace_id));
end
$function$
