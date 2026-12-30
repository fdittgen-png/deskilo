-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_first_run(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w public.workspaces;
  v_run public.billing_runs;
  v_today date := public.workspace_today(p_workspace_id);
  v_first date := date_trunc('month', v_today)::date;
  v_advance integer;
  v_looked date;
  v_due text[];
  v_subscriptions boolean;
  v_usage boolean;
  v_zero boolean;
  r record;
  v_invoices integer := 0;
  v_reminders integer := 0;
  v_entries integer := 0;
begin
  select * into w from public.workspaces x where x.id = p_workspace_id;
  select * into v_run from public.billing_runs x where x.workspace_id = p_workspace_id;
  v_advance := public.billing_advance_days(coalesce(w.billing_rules, '{}'));
  v_looked := coalesce(v_run.looked_through, (w.created_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date);
  v_due := array(select public.billing_periods_due(v_today, v_advance, v_looked)
                 union select public.billing_periods_due(v_today, least(v_advance, v_run.advance_days), v_looked));
  v_subscriptions := public.feature_effective_in(w.feature_flags, 'invoicing') and public.feature_effective_in(w.feature_flags, 'subscriptionInvoices')
                     and coalesce((w.billing_rules ->> 'subscription_auto')::boolean, true) and public.invoice_issuing_enabled(p_workspace_id, 'subscription');
  v_usage := public.feature_effective_in(w.feature_flags, 'invoicing') and public.feature_effective_in(w.feature_flags, 'usageInvoices')
             and coalesce((w.billing_rules ->> 'usage_auto')::boolean, true) and public.invoice_issuing_enabled(p_workspace_id, 'usage')
             and v_first > coalesce(v_run.started_on, v_looked);
  v_zero := coalesce((w.billing_rules ->> 'usage_when_zero')::boolean, false);
  for r in
    with people as (
      select m.id, m.status from public.members m where m.workspace_id = p_workspace_id and m.status in ('active', 'paused') and not m.is_kiosk
      union all
      select m.id, m.status from public.members_left_since(p_workspace_id, (v_first - make_interval(months => 1))::date) l
        join public.members m on m.id = l where m.workspace_id = p_workspace_id and m.status not in ('active', 'paused') and not m.is_kiosk)
    select p.id, d.period, 'subscription' as kind, false as zero
      from people p cross join lateral (
        select x as period from unnest(v_due) x where x > to_char(v_first, 'YYYY-MM') or public.billing_member_there_on(p.id, v_first)
        union
        select f.period from public.billing_refusals f
         where f.workspace_id = p_workspace_id and f.kind = 'subscription' and f.subject_id = p.id and f.period = to_char(v_first, 'YYYY-MM')
           and public.billing_member_there_on(p.id, v_first)) d
     where v_subscriptions
    union all
    select p.id, to_char(v_first - 1, 'YYYY-MM'), 'usage', v_zero and p.status = 'active' from people p where v_usage
  loop
    if not public.billing_month_done(r.id, r.period, r.kind) and public.billing_month_owed(r.id, r.period, r.kind)
       and (r.zero or jsonb_array_length(public.invoice_lines_for(r.id, r.period, r.kind)) > 0) then
      v_invoices := v_invoices + 1;
    end if;
  end loop;
  if public.feature_effective_in(w.feature_flags, 'paymentReminders') and coalesce((w.dunning_rules ->> 'automatic')::boolean, false) then
    select count(*) into v_reminders from public.invoices i
     where i.workspace_id = p_workspace_id and i.voided_at is null and i.total_cents > 0 and i.settled_by_invoice_id is null
       and coalesce((public.invoice_dunning_state_core(i.id, public.business_now(p_workspace_id)) ->> 'automatic_allowed')::boolean, false);
  end if;
  if public.feature_effective_in(w.feature_flags, 'scheduledExpenses') then
    for r in
      select s.*, coalesce(s.anchor_on, s.starts_on) as anchor,
             public.expense_schedule_index(coalesce(s.anchor_on, s.starts_on), s.unit, s.every, s.next_due) as k
        from public.expense_schedules s where s.workspace_id = p_workspace_id and s.status = 'active' and s.next_due <= v_today
    loop
      for i in 0 .. v_today - r.next_due loop
        exit when public.expense_schedule_due(r.anchor, r.unit, r.every, r.k + i) > least(v_today, coalesce(r.ends_on, v_today))
               or r.occurrences_done + i >= r.repeat_count;
        v_entries := v_entries + 1;
      end loop;
    end loop;
  end if;
  return jsonb_build_object('invoices', v_invoices, 'reminders', v_reminders, 'entries', v_entries);
end
$function$
