-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscriptions_bill_due(p_workspace_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date;
  v_next date;
  v_advance int;
  s public.session_subscriptions;
  v_period date;
  v_count int := 0;
  v_state text;
  v_detail text;
begin
  if auth.uid() is not null and not public.has_permission(p_workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'the subscriptions are billed by whoever issues invoices');
  end if;
  if not public.feature_effective(p_workspace_id, 'sessionPasses') then
    return 0;
  end if;
  -- nothing can be issued while the business has closed issuing: that is a choice, not a refusal to keep
  if not public.invoice_issuing_enabled(p_workspace_id, 'full') then
    return 0;
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  v_today := public.workspace_today(p_workspace_id);
  v_next := date_trunc('month', v_today + make_interval(months => 1))::date;
  v_advance := least(greatest(coalesce((select (w.billing_rules ->> 'subscription_advance_days')::int
                                           from public.workspaces w where w.id = p_workspace_id), 3), 0), 28);
  for s in select * from public.session_subscriptions x where x.workspace_id = p_workspace_id and x.start_date <= v_next
            order by x.id for update loop
    perform public.session_subscription_settle_end(s);
    for v_period in select unnest(array[date_trunc('month', v_today)::date] ||
                                  case when v_today >= v_next - v_advance then array[v_next] else '{}'::date[] end) loop
      continue when (v_period + make_interval(months => 1))::date - 1 < s.start_date;
      continue when s.end_date < (v_period + make_interval(months => 1))::date - 1;
      -- a further month counts on a first one that was paid, or sold on credit
      continue when public.session_subscription_waits(s.id);
      continue when s.state <> 'active' and s.state_from <= v_period;
      -- each month of each subscription on its own: one that cannot be billed stops no other
      begin
        if public.session_subscription_bill(s, to_char(v_period, 'YYYY-MM')) then
          v_count := v_count + 1;
        end if;
      exception when others then
        if public.billing_run_collided(sqlstate) then raise; end if;
        get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
        perform public.billing_refusal_keep(p_workspace_id, s.member_id, 'studio_subscription', s.id,
                                            to_char(v_period, 'YYYY-MM'), v_state, v_detail);
      end;
    end loop;
  end loop;
  perform public.billing_refusals_clear(p_workspace_id, 'studio_subscription');
  return v_count;
end;
$function$
