-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_provider_settlement_v1(p_workspace_id uuid, p_provider text, p_settlement_id text, p_amount_cents bigint, p_currency text, p_arrival_date date, p_status text, p_costs jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_currency text := upper(coalesce(p_currency, ''));
  v_costs jsonb;
  v_payout public.provider_payouts;
  v_reason text;
  v_answer jsonb;
  v_n int := 0;
  v_review uuid;
  v_first boolean;
  v_reported jsonb;
begin
  -- Two reports of one settlement at the same moment (the on-demand fetch
  -- beside a scheduled poll): the second waits here and then reads what the
  -- first booked, so it answers "unchanged" instead of inserting the costs
  -- again into a unique violation.
  perform pg_advisory_xact_lock(hashtextextended(
    'provider_settlement:' || p_workspace_id::text || '|' || p_provider || '|' || p_settlement_id, 0));

  -- The report's costs in the canonical form: a cost names its own currency
  -- or is in the settlement's; lines with the same period, method,
  -- description and currency (the same fee at two rates in one month) are
  -- one cost with their counts and nets summed, as the table keeps one row
  -- per period, method and description. Nothing reported is lost, and the
  -- comparison stays total.
  select coalesce(jsonb_agg(jsonb_build_object(
           'period', g.period, 'method', g.method, 'description', g.description,
           'cost_count', g.cost_count, 'amount_net_cents', g.amount_net_cents, 'currency', g.currency)
         order by g.period, g.method, g.description, g.currency), '[]'::jsonb)
    into v_costs
    from (select x.period, coalesce(x.method, '') as method, coalesce(x.description, '') as description,
                 upper(coalesce(nullif(x.currency, ''), v_currency)) as currency,
                 sum(x.cost_count)::int as cost_count, sum(x.amount_net_cents)::bigint as amount_net_cents
            from jsonb_to_recordset(coalesce(p_costs, '[]'::jsonb))
                 as x(period text, method text, description text, cost_count int, amount_net_cents bigint, currency text)
           group by 1, 2, 3, 4) g;

  select * into v_payout from public.provider_payouts
   where workspace_id = p_workspace_id and provider = p_provider and payout_id = p_settlement_id;
  if exists (select 1 from jsonb_array_elements(v_costs) c where c ->> 'currency' <> v_currency) then
    v_reason := 'currency_mismatch';
  elsif v_payout.id is not null
        and (v_payout.amount_cents, v_payout.currency) is distinct from (p_amount_cents, v_currency) then
    v_reason := 'amount_changed';
  elsif v_payout.id is not null
        and public.provider_settlement_cost_set(p_workspace_id, p_provider, p_settlement_id) <> v_costs then
    v_reason := 'costs_changed';
  end if;

  if v_reason is not null then
    v_reported := jsonb_build_object('amount_cents', p_amount_cents, 'currency', v_currency,
                                     'arrival_date', p_arrival_date, 'status', p_status, 'costs', v_costs);
    -- The provider repeating, after a person dealt with it, the report of
    -- the latest handled review (no review of this kind waiting): nothing is
    -- written and no one is told. A different report becomes a new waiting
    -- review below; a waiting one keeps absorbing newer reports silently.
    -- The settlement's lock is held, so this read is safe.
    if not exists (select 1 from public.provider_settlement_reviews
                    where workspace_id = p_workspace_id and provider = p_provider
                      and settlement_id = p_settlement_id and reason = v_reason
                      and handled_at is null)
       and (select r.reported from public.provider_settlement_reviews r
             where r.workspace_id = p_workspace_id and r.provider = p_provider
               and r.settlement_id = p_settlement_id and r.reason = v_reason
             order by r.handled_at desc limit 1) = v_reported then
      return jsonb_build_object('outcome', 'refused', 'reason', v_reason, 'costs_added', 0);
    end if;
    insert into public.provider_settlement_reviews
      (workspace_id, provider, settlement_id, reason, reported)
    values (p_workspace_id, p_provider, p_settlement_id, v_reason, v_reported)
    on conflict (workspace_id, provider, settlement_id, reason) where handled_at is null do update
      set reported = excluded.reported, last_reported_at = now()
    returning id, (xmax = 0) into v_review, v_first;
    -- #3510: the people who may see the finances are told once per
    -- settlement and reason, when the review is first kept.
    if v_first then
      perform public.alert_settlement_review(v_review);
    end if;
    return jsonb_build_object('outcome', 'refused', 'reason', v_reason, 'costs_added', 0);
  end if;

  v_answer := public.record_provider_payout_v1(
    p_workspace_id, p_provider, p_settlement_id, p_amount_cents, v_currency, p_arrival_date, p_status, '{}'::text[]);
  if v_payout.id is null then
    insert into public.provider_settlement_costs
      (workspace_id, provider, settlement_id, period, method, description, cost_count, amount_net_cents, currency)
    select p_workspace_id, p_provider, p_settlement_id, c ->> 'period', c ->> 'method', c ->> 'description',
           (c ->> 'cost_count')::int, (c ->> 'amount_net_cents')::bigint, c ->> 'currency'
      from jsonb_array_elements(v_costs) c;
    get diagnostics v_n = row_count;
    return v_answer || jsonb_build_object('outcome', 'new', 'costs_added', v_n);
  end if;
  return v_answer || jsonb_build_object('outcome', 'unchanged', 'costs_added', 0);
end;
$function$
