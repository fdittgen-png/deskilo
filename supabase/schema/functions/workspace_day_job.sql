-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_day_job(p_workspace_id uuid, p_job text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_made integer;
  v_left record;
begin
  case p_job
    when 'deskilo-payment-reminders' then v_made := public.sweep_payment_reminders(p_workspace_id);
    when 'deskilo-expense-schedules' then v_made := public.sweep_expense_schedules(p_workspace_id);
    when 'deskilo-member-terms' then v_made := public.apply_due_member_term_changes(p_workspace_id);
    when 'deskilo-billing-invoices' then v_made := public.billing_business_run(p_workspace_id);
  end case;
  -- The night run writes a failure down and goes on to the next business. Here there is one business, and its day has to stop.
  select r.code, r.kind, case when r.code in ('refused', 'server_fault') then coalesce(r.detail, r.code) else r.code end as own into v_left from public.billing_refusals r
   where r.workspace_id = p_workspace_id and r.member_id is null
     and r.kind = any (case p_job when 'deskilo-expense-schedules' then array['expense_schedule']
                                  when 'deskilo-billing-invoices' then array['studio_subscription'] end)
   order by r.last_at desc limit 1;
  if v_left.code is not null then
    perform public.refuse('DKT06', jsonb_build_object('reason', v_left.kind, 'code', v_left.code, 'own', v_left.own), 'the job stopped: ' || v_left.kind || ' ' || v_left.code);
  end if;
  return v_made;
end
$function$
