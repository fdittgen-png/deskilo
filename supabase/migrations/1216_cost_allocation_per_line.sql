-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (kpi_cost_allocation patched at asserted anchors, same parameters, refusals and codes: its answer is version 2 and
-- gains placed_minor, a placed_minor per resource and a sites list; every key of version 1 stays. kpi_registry restated
-- with the figure at version 2. One new reader, kpi_cost_allocation_lines, and one internal function. An app of the last release shows the cost allocation card as before, with the cents of
-- each line spread once, and does not offer the lines behind an amount.)
--
-- #5208 -- the cost allocation spreads each cost line once.
--
--   * cost_allocation_line_shares(ws, start, cut), internal: every operating line of the days, with how it is shared.
--     A line that names a resource (0587: resource_kind, resource_id) is placed whole on it ('placed'), before any
--     category rule; a line rule naming it too is a conflict. A line that names only a site (cost_site_id) follows
--     its rule as any line does, and what no rule spreads is placed whole on the site ('site') instead of staying
--     unallocated. Two rules of the same reach on a line are a conflict and leave it unallocated. Otherwise the
--     governing rule revision spreads the LINE's own cost by largest
--     remainder, the extra units to the largest remainders, a tie to the resource that sorts first (kind, then id).
--     Before this file the cost of every line under one revision was summed over the months asked and spread once,
--     so a month and the range holding it gave other cents (1:1:1, 1.00 in January and in February: 34/33/33 each
--     month, 67/67/66 for both). Now the shares are added per resource: the range is the sum of its months.
--   * kpi_cost_allocation(ws, from, to), version 2: direct_minor counts placed lines and rules with one positive
--     weight, placed_minor the placed part of it; each resource says what was placed on it; `sites` says per site
--     what was placed on it and what its resources received (purchase_resource_site). The two lists are never added.
--   * kpi_cost_allocation_lines(ws, from, to, kind, id): the shares behind one resource's or one site's amount, each
--     with its line, document, rule and revision, at most 200 by date; it asks the figure first, so it refuses what
--     the figure refuses (right, feature, months, currency) with the same codes; a kind that is no level, office,
--     desk, seat or site names no line.
--   * kpi_registry(): finance.cost_allocation at version 2. A saved view pins the version of each card
--     (bi_saved_view.dart, savedVersion): a view saved with this card at version 1 drops the card until it is saved
--     again. The batch and the exported reports do not answer this measure (bi_query_batch_v1).

create or replace function public.cost_allocation_line_shares(p_workspace_id uuid, p_start date, p_cut date)
returns table (line_id uuid, purchase_id uuid, dated date, currency text, cost bigint, line_first boolean,
               outcome text, rule_row uuid, rule_id uuid, revision integer, basis text, positive integer,
               total_weight bigint, resource_kind text, resource_id text, minor bigint)
language sql stable security definer set search_path = public as $fn$
  with lines as (
    -- 0529's cost of an operating line, by the document's date, and the place the line names.
    select l.id, l.purchase_id, d.category, d.currency, coalesce(d.original_date, d.received_on) as dated,
           l.cost_site_id, l.resource_kind as place_kind, l.resource_id as place_id,
           ((case when d.kind = 'credit_note' then -1 else 1 end)
           * (case when l.net_cents is null then l.gross_cents
                   when l.nonrecoverable_tax_cents is null then l.net_cents + l.tax_cents
                   else l.net_cents + l.nonrecoverable_tax_cents end))::bigint as cost
      from public.purchase_lines l
      join public.purchase_documents d on d.id = l.purchase_id and d.workspace_id = l.workspace_id
     where l.workspace_id = p_workspace_id and d.state = 'approved'
       and d.kind in ('bill', 'credit_note', 'member_receipt')
       and l.recognition_kind = 'operating'
       and coalesce(d.original_date, d.received_on) between p_start and p_cut
  ), governing as (
    -- For each line and rule: the rule's highest revision in force that day.
    select distinct on (ln.id, r.rule_id) ln.id as line_id, r.id, r.rule_id, r.purchase_line_id, r.retired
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
    select ln.*,
           exists (select 1 from live g where g.line_id = ln.id and g.purchase_line_id is not null) as line_ruled,
           (select count(*) from live g where g.line_id = ln.id
             and (g.purchase_line_id is not null) = exists (
               select 1 from live g2 where g2.line_id = ln.id and g2.purchase_line_id is not null)) as claims,
           (select g.id from live g where g.line_id = ln.id
             order by (g.purchase_line_id is null), g.rule_id limit 1) as rule_row
      from lines ln
  ), decided as (
    -- A resource the line names comes before a category rule, and a line rule on it is a conflict; a site alone
    -- holds what no rule spreads.
    select c.*,
           case when c.place_kind is not null and c.line_ruled then 'conflict'
                when c.place_kind is not null then 'placed'
                when c.claims > 1 then 'conflict'
                when c.claims = 1 then 'rule'
                when c.cost_site_id is not null then 'site'
                else 'none' end as outcome
      from chosen c
  ), weights as (
    select dc.id as line_id, dc.cost,
           w ->> 'resource_kind' as kind, w ->> 'resource_id' as rid, (w ->> 'weight')::bigint as weight,
           (sum((w ->> 'weight')::bigint) over (partition by dc.id))::bigint as weight_sum
      from decided dc
      join public.bi_cost_allocation_rules r on r.id = dc.rule_row
      cross join lateral jsonb_array_elements(r.weights) w
     where dc.outcome = 'rule'
  ), parts as (
    select wt.*, abs(wt.cost) * wt.weight / wt.weight_sum as floor_part,
           abs(wt.cost) * wt.weight % wt.weight_sum as remainder
      from weights wt where wt.weight_sum > 0
  ), ranked as (
    -- Each line spread once: the units left go to the largest remainders, a tie to the resource that sorts first.
    select p.*, row_number() over (partition by p.line_id order by p.remainder desc, p.kind, p.rid) as rank,
           abs(p.cost) - (sum(p.floor_part) over (partition by p.line_id))::bigint as units_left
      from parts p
  ), shares as (
    select rk.line_id, rk.kind, rk.rid,
           (case when rk.cost < 0 then -1 else 1 end)
             * (rk.floor_part + case when rk.rank <= rk.units_left then 1 else 0 end) as minor
      from ranked rk
  )
  select dc.id, dc.purchase_id, dc.dated, dc.currency, dc.cost,
         row_number() over (partition by dc.id order by s.kind, s.rid) = 1,
         dc.outcome, r.id, r.rule_id, r.revision, r.basis,
         (select count(*) from jsonb_array_elements(r.weights) w where (w ->> 'weight')::bigint > 0)::integer,
         (select coalesce(sum((w ->> 'weight')::bigint), 0) from jsonb_array_elements(r.weights) w)::bigint,
         coalesce(s.kind, case dc.outcome when 'placed' then dc.place_kind when 'site' then 'site' end),
         coalesce(s.rid, case dc.outcome when 'placed' then dc.place_id::text
                                         when 'site' then dc.cost_site_id::text end),
         coalesce(s.minor, case when dc.outcome in ('placed', 'site') then dc.cost else 0 end)::bigint
    from decided dc
    left join public.bi_cost_allocation_rules r on r.id = dc.rule_row and dc.outcome = 'rule'
    left join shares s on s.line_id = dc.id;
$fn$;
revoke execute on function public.cost_allocation_line_shares(uuid, date, date) from public, anon, authenticated;

-- kpi_cost_allocation (0531) patched at asserted anchors: its rights, feature, months and currency checks stay as
-- they are; the computation between `with lines as (` and its `into` reads the shares of each line, and the answer
-- says version 2 with placed_minor and sites.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if position(p_old in p_def) > 0 then
    return replace(p_def, p_old, p_new);
  end if;
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'), 'g');
  return case when v_out = p_def then null else v_out end;
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

-- The text from the one occurrence of p_from through the first p_to after it, replaced by p_new; null when p_from is
-- missing or not unique, or p_to does not follow it.
create or replace function pg_temp.span_replace(p_def text, p_from text, p_to text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_at integer;
  v_end integer;
begin
  v_at := position(p_from in p_def);
  if v_at = 0 or position(p_from in substr(p_def, v_at + 1)) > 0 then
    return null;
  end if;
  v_end := position(p_to in substr(p_def, v_at));
  if v_end = 0 then
    return null;
  end if;
  return substr(p_def, 1, v_at - 1) || p_new || substr(p_def, v_at + v_end - 1 + length(p_to));
end
$f$;
revoke execute on function pg_temp.span_replace(text, text, text, text) from public;

do $migration$
declare
  v_def text;
  v_step record;
begin
  select pg_get_functiondef('public.kpi_cost_allocation(uuid,text,text)'::regprocedure) into v_def;
  v_def := pg_temp.span_replace(v_def, $from$  with lines as ($from$,
    $to$    into v_total, v_direct, v_shared, v_conflicts, v_mixed, v_resources, v_rules;$to$,
    $new$  with ls as materialized (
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
                    from ls where ls.minor <> 0 and ls.outcome in ('rule', 'placed')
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
             'site_id', z.site_id, 'name', coalesce(si.name, ''),
             'placed_minor', z.placed::text, 'resources_minor', z.received::text)
             order by z.site_id)
            from (select q.site_id,
                         coalesce(sum(q.minor) filter (where q.on_site), 0) as placed,
                         coalesce(sum(q.minor) filter (where not q.on_site), 0) as received
                    from (select case when ls.outcome = 'site' then ls.resource_id::uuid
                                      else (select rs.site_id from public.purchase_resource_site(
                                              p_workspace_id, ls.resource_kind, ls.resource_id::uuid) rs) end as site_id,
                                 ls.outcome = 'site' as on_site, ls.minor
                            from ls where ls.minor <> 0 and ls.outcome in ('rule', 'placed', 'site')) q
                   where q.site_id is not null
                   group by q.site_id) z
            left join public.sites si on si.id = z.site_id), '[]'::jsonb)
    into v_total, v_direct, v_shared, v_placed, v_conflicts, v_mixed, v_resources, v_rules, v_sites;$new$);
  if v_def is null then
    raise exception '1216: kpi_cost_allocation computation span missing' using errcode = 'P0001';
  end if;
  for v_step in
    select * from (values
      (1, 'declarations',
       $old$  v_resources jsonb; v_rules jsonb;$old$,
       $new$  v_resources jsonb; v_rules jsonb; v_sites jsonb; v_placed bigint;$new$),
      (2, 'the version',
       $old$    'kpi', 'finance.cost_allocation', 'version', 1,$old$,
       $new$    'kpi', 'finance.cost_allocation', 'version', 2,$new$),
      (3, 'the placed part',
       $old$    'shared_minor', v_shared::text,$old$,
       $new$    'shared_minor', v_shared::text,
    'placed_minor', v_placed::text,$new$),
      (4, 'the sites',
       $old$    'rules', v_rules,$old$,
       $new$    'rules', v_rules,
    'sites', v_sites,$new$)
    ) as s(n, what, old_text, new_text) order by n
  loop
    v_def := pg_temp.anchor_replace(v_def, v_step.old_text, v_step.new_text);
    if v_def is null then
      raise exception '1216: kpi_cost_allocation anchor % (%) missing', v_step.n, v_step.what
        using errcode = 'P0001';
    end if;
  end loop;
  execute v_def;
end
$migration$;

create or replace function public.kpi_cost_allocation_lines(
  p_workspace_id uuid, p_from text, p_to text, p_resource_kind text, p_resource_id uuid
) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_currency text; v_start date; v_cut date;
  v_lines jsonb; v_count bigint;
  -- the most shares one answer holds: a bounded read, the rest named by line_count
  v_limit constant integer := 200;
begin
  -- The figure's own refusals (its right, its feature, the months, the currency): the lines are read under them.
  v_currency := public.kpi_cost_allocation(p_workspace_id, p_from, p_to) ->> 'currency';
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + make_interval(months => 1))::date - 1;

  with ls as materialized (
    select * from public.cost_allocation_line_shares(p_workspace_id, v_start, v_cut)
  ), hit as (
    -- A resource's shares; a site's placed lines and the shares of the resources on it. A kind that is no level,
    -- office, desk, seat or site names nothing.
    select ls.* from ls
     where ls.minor <> 0 and ls.outcome in ('rule', 'placed', 'site')
       and ((ls.resource_kind = p_resource_kind and ls.resource_id = p_resource_id::text)
            or (p_resource_kind = 'site' and ls.outcome <> 'site'
                and (select rs.site_id from public.purchase_resource_site(
                       p_workspace_id, ls.resource_kind, ls.resource_id::uuid) rs) = p_resource_id))
  ), numbered as (
    select h.*, row_number() over (order by h.dated, h.line_id, h.resource_kind, h.resource_id) as n,
           count(*) over () as total
      from hit h
  )
  select coalesce(jsonb_agg(jsonb_build_object(
             'purchase_line_id', n.line_id, 'purchase_id', n.purchase_id, 'line_no', l.line_no,
             'description', l.description, 'reference', coalesce(d.original_reference, ''),
             'dated', n.dated, 'line_cost_minor', n.cost::text, 'share_minor', n.minor::text,
             'outcome', n.outcome, 'rule_id', n.rule_id, 'revision', n.revision, 'basis', n.basis,
             'resource_kind', n.resource_kind, 'resource_id', n.resource_id)
             order by n.n) filter (where n.n <= v_limit), '[]'::jsonb),
         coalesce(max(n.total), 0)
    into v_lines, v_count
    from numbered n
    join public.purchase_lines l on l.id = n.line_id
    join public.purchase_documents d on d.id = n.purchase_id;

  return jsonb_build_object(
    'kpi', 'finance.cost_allocation', 'version', 2,
    'from', p_from, 'to', p_to, 'currency', v_currency,
    'resource_kind', p_resource_kind, 'resource_id', p_resource_id,
    'lines', v_lines, 'line_count', v_count, 'limit', v_limit, 'truncated', v_count > v_limit);
end
$fn$;
revoke execute on function public.kpi_cost_allocation_lines(uuid, text, text, text, uuid) from public, anon;
grant execute on function public.kpi_cost_allocation_lines(uuid, text, text, text, uuid) to authenticated;

-- The registry restated whole with finance.cost_allocation at version 2 (kpi_registry_sql_test holds it equal to the
-- Dart catalogue).
-- restates 1211
create or replace function public.kpi_registry()
returns jsonb
language sql immutable set search_path = public as $registry$
  select '{"capacity.seat_utilisation":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"reservation_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"finance.invoiced":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.collected":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_matched_at","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.ap_outstanding":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.member_reimbursements_due":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.pending_reviews":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.recorded_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_reported_paid","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.operating_costs":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.acquisitions":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.recorded_contribution":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.book_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"book_value_period","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.contribution_after_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.unbilled_commitments":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"occurrence_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.cost_allocation":{"version":2,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.forecast_outflows":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"people.active_memberships_current":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sales.overdue_receivables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"operations.pending_actions_current":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"customers.payment_behaviour":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.dunning_load":{"version":1,"unit":"count","aggregation":"sum","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.credit_and_writeoff":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.concentration":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.category_spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.payment_punctuality":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"payable_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.billing_lag":{"version":1,"unit":"days","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.delivery":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_kind":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_service":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.room_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.unit_prices":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.product_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.vendor_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_inflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_unallocated":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]}}'::jsonb;
$registry$;
revoke execute on function public.kpi_registry() from public, anon;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1216);
