-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_business_run(p_workspace_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_run public.billing_runs;
  v_member record;
  v_period text;
  v_rules jsonb;
  v_today date;
  v_first date;
  v_this text;
  v_last text;
  v_advance int;
  v_looked date;
  v_started date;
  v_due text[];
  v_subscriptions boolean;
  v_usage boolean;
  v_n int := 0;
begin
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  -- the changes due today are in force before anything is invoiced
  perform public.apply_due_member_term_changes(p_workspace_id);
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  if v_ws.id is null then return 0; end if;
  -- the night run has no person: it may read the figures of this business, and of no other, until it is done with it
  if auth.uid() is null then
    perform set_config('deskilo.billing_run', p_workspace_id::text, true);
  end if;
  select * into v_run from public.billing_runs r where r.workspace_id = p_workspace_id;
  v_rules := coalesce(v_ws.billing_rules, '{}'::jsonb);
  v_today := public.workspace_today(p_workspace_id);
  v_first := date_trunc('month', v_today)::date;
  v_this := to_char(v_first, 'YYYY-MM');
  v_last := to_char(v_first - 1, 'YYYY-MM');
  v_advance := public.billing_advance_days(v_rules);
  -- a business created since has no row yet: its own first day is where it starts
  v_looked := coalesce(v_run.looked_through,
                       (v_ws.created_at at time zone coalesce(nullif(v_ws.timezone, ''), 'UTC'))::date);
  v_started := coalesce(v_run.started_on, v_looked);
  -- with the days in force now and with those of the last run: a month whose day moved into the past is not lost
  v_due := array(select public.billing_periods_due(v_today, v_advance, v_looked)
                 union
                 select public.billing_periods_due(v_today, least(v_advance, v_run.advance_days), v_looked)
                 order by 1);
  v_subscriptions := public.feature_effective_in(v_ws.feature_flags, 'invoicing')
                 and public.feature_effective_in(v_ws.feature_flags, 'subscriptionInvoices')
                 and coalesce((v_rules ->> 'subscription_auto')::boolean, true)
                 and public.invoice_issuing_enabled(p_workspace_id, 'subscription');
  v_usage := public.feature_effective_in(v_ws.feature_flags, 'invoicing')
         and public.feature_effective_in(v_ws.feature_flags, 'usageInvoices')
         and coalesce((v_rules ->> 'usage_auto')::boolean, true)
         and public.invoice_issuing_enabled(p_workspace_id, 'usage')
         -- a month that ended before the business started is issued only when somebody who issues invoices starts the run
         and (auth.uid() is not null or v_first > v_started);

  if v_subscriptions or v_usage then
    for v_member in
      select m.id, m.status from public.members m
       where m.workspace_id = p_workspace_id and m.status in ('active', 'paused') and not m.is_kiosk
      union all
      -- who left since the last month began; the months they were not there in are left out one by one below
      select m.id, m.status from public.members_left_since(p_workspace_id, (v_first - make_interval(months => 1))::date) l
        join public.members m on m.id = l
       where m.workspace_id = p_workspace_id and m.status not in ('active', 'paused') and not m.is_kiosk
       order by id
    loop
      if v_subscriptions then
        for v_period in
          select p from unnest(v_due) p where p > v_this or public.billing_member_there_on(v_member.id, v_first)
          union
          -- refused earlier this month: tried again while the month lasts
          select r.period from public.billing_refusals r
           where r.workspace_id = p_workspace_id and r.kind = 'subscription' and r.subject_id = v_member.id
             and r.period = v_this and public.billing_member_there_on(v_member.id, v_first)
          union
          -- resumed from a pause on the first of this month, or in the days before it on which the month was issued
          select v_this
           where exists (select 1 from public.member_term_changes c
                          where c.member_id = v_member.id and c.kind = 'status' and c.state = 'applied'
                            and c.from_status = 'paused' and c.to_status = 'active'
                            and c.due_on >= v_first - v_advance and c.due_on <= v_first)
          order by 1
        loop
          if public.billing_invoice_try(p_workspace_id, v_member.id, v_period, 'subscription', false) then
            v_n := v_n + 1;
          end if;
        end loop;
      end if;
      -- the use of the month that is over, so the figures can no longer move
      if v_usage and public.billing_invoice_try(p_workspace_id, v_member.id, v_last, 'usage',
           coalesce((v_rules ->> 'usage_when_zero')::boolean, false) and v_member.status = 'active') then
        v_n := v_n + 1;
      end if;
    end loop;
  end if;
  perform public.billing_refusals_clear(p_workspace_id, 'subscription');
  perform public.billing_refusals_clear(p_workspace_id, 'usage');

  -- a studio whose subscriptions fail as a whole keeps the invoices issued above
  begin
    v_n := v_n + public.session_subscriptions_bill_due(p_workspace_id);
    perform public.billing_run_went_through(p_workspace_id, 'studio_subscription');
  exception when others then
    if public.billing_run_collided(sqlstate) then raise; end if;
    perform public.billing_run_failed(p_workspace_id, 'studio_subscription', sqlstate);
  end;

  insert into public.billing_runs as r (workspace_id, looked_through, started_on, advance_days, ran_at, issued, not_issued)
  values (p_workspace_id, greatest(v_looked, v_today), v_started, v_advance, clock_timestamp(), v_n,
          (select count(*) from public.billing_refusals f
            where f.workspace_id = p_workspace_id and f.member_id is not null
              and f.kind in ('subscription', 'usage', 'studio_subscription')))
  on conflict (workspace_id) do update
    set looked_through = excluded.looked_through, advance_days = excluded.advance_days, ran_at = excluded.ran_at,
        issued = excluded.issued + case when r.ran_at is not null and r.looked_through = excluded.looked_through then r.issued else 0 end,
        not_issued = excluded.not_issued;
  perform set_config('deskilo.billing_run', '', true);
  return v_n;
end;
$function$
