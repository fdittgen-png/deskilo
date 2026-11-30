-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sweep_billing_invoices(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws record;
  v_member record;
  v_rules jsonb;
  v_flags jsonb;
  v_tz text;
  v_today date;
  v_next_start date;
  v_next_period text;
  v_last_period text;
  v_advance int;
  v_total int := 0;
begin
  if auth.uid() is not null then
    if p_workspace_id is null then raise exception 'workspace required'; end if;
    if not public.has_permission(p_workspace_id, 'issueInvoices') then
      raise exception 'not an admin of this workspace' using errcode = 'DKN01';
    end if;
  end if;

  -- #3858: the changes due today are in force before anything is invoiced
  perform public.apply_due_member_term_changes(p_workspace_id);
  for v_ws in
    select w.id, w.billing_rules, w.timezone, w.feature_flags
      from public.workspaces w
     where (p_workspace_id is null or w.id = p_workspace_id)
       and public.feature_effective_in(w.feature_flags, 'invoicing')
     order by w.id -- #3858: the order the nightly job locks businesses in
  loop
    v_rules := coalesce(v_ws.billing_rules, '{}'::jsonb);
    v_flags := coalesce(v_ws.feature_flags, '{}'::jsonb);
    -- The WORKSPACE's calendar decides when a month starts, not UTC's:
    -- east of UTC the first of the month arrives hours earlier, and a
    -- subscription invoice that lands a day late is a late invoice.
    v_tz := coalesce(nullif(v_ws.timezone, ''), 'UTC');
    v_today := (now() at time zone v_tz)::date;
    v_next_start := date_trunc('month', v_today + interval '1 month')::date;
    v_next_period := to_char(v_next_start, 'YYYY-MM');
    v_last_period :=
      to_char(date_trunc('month', v_today) - interval '1 month', 'YYYY-MM');
    v_advance := least(greatest(
      coalesce((v_rules ->> 'subscription_advance_days')::int, 3), 0), 28);

    for v_member in
      select m.id, m.status from public.members m
       where m.workspace_id = v_ws.id and m.status in ('active', 'paused') and not m.is_kiosk -- #3858
       order by m.id
    loop
      -- SUBSCRIPTION, for the month AHEAD, once we are inside the advance
      -- window. Every failure here is expected traffic — already issued,
      -- or this member has no fee — and must not abort the workspace.
      if coalesce((v_rules ->> 'subscription_auto')::boolean, true)
         and public.feature_effective_in(v_flags, 'subscriptionInvoices')
         and v_today >= v_next_start - make_interval(days => v_advance)
      then
        begin
          perform public.create_invoice(
            v_ws.id, v_member.id, v_next_period, null, false,
            'subscription', false);
          v_total := v_total + 1;
        exception when others then
          null;
        end;
      end if;

      -- USAGE, for the month just FINISHED, so the figures can no longer
      -- move. `usage_when_zero` decides whether a member who owes nothing
      -- extra still receives the document that says so.
      -- #3858: this month, for a member resumed from a pause on its first
      -- day or in the advance window before it
      if coalesce((v_rules ->> 'subscription_auto')::boolean, true)
         and public.feature_effective_in(v_flags, 'subscriptionInvoices')
         and exists (select 1 from public.member_term_changes c
                      where c.member_id = v_member.id and c.kind = 'status' and c.state = 'applied'
                        and c.from_status = 'paused' and c.to_status = 'active'
                        and c.due_on >= date_trunc('month', v_today)::date - v_advance
                        and c.due_on <= date_trunc('month', v_today)::date)
         -- at most once: never again after an invoice of any state, voided included
         and not exists (select 1 from public.invoices i
                           where i.member_id = v_member.id and i.period = to_char(v_today, 'YYYY-MM')
                             and i.kind in ('subscription', 'full'))
      then
        begin
          perform public.create_invoice(
            v_ws.id, v_member.id, to_char(v_today, 'YYYY-MM'), null, false,
            'subscription', false);
          v_total := v_total + 1;
        exception when others then
          null;
        end;
      end if;

      if coalesce((v_rules ->> 'usage_auto')::boolean, true)
         and public.feature_effective_in(v_flags, 'usageInvoices')
      then
        begin
          perform public.create_invoice(
            v_ws.id, v_member.id, v_last_period, null, false, 'usage',
            coalesce((v_rules ->> 'usage_when_zero')::boolean, false) and v_member.status = 'active');
          v_total := v_total + 1;
        exception when others then
          null;
        end;
      end if;
    end loop;
  end loop;
  return v_total;
end;
$function$
