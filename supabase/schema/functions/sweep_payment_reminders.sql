-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sweep_payment_reminders(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws record;
  v_inv record;
  v_state jsonb;
  v_level int;
  v_owner uuid;
  v_event_id uuid;
  v_reminder_id uuid;
  v_intent_id uuid;
  v_total int := 0;
  v_started timestamptz := clock_timestamp(); -- real time: how long the job took
  v_failures jsonb := '[]'::jsonb;
begin
  if auth.uid() is not null then
    if p_workspace_id is null then
      raise exception 'workspace required' using errcode = 'DKX13', detail = 'request';
    end if;
    if not public.has_permission(p_workspace_id, 'issueInvoices') then
      raise exception 'not an admin of this workspace' using errcode = 'DKN01';
    end if;
  end if;

  for v_ws in
    select w.id, w.feature_flags, w.dunning_rules, w.timezone
      from public.workspaces w
     where p_workspace_id is null or w.id = p_workspace_id
     order by w.id
  loop
    begin
      -- automation is an explicit choice of the owner, never a default
      continue when not public.feature_effective_in(v_ws.feature_flags, 'paymentReminders')
                 or not coalesce((v_ws.dunning_rules ->> 'automatic')::boolean, false);
      if p_workspace_id is null then
        -- what every invoice of the business reads: unreadable, it is one failure of the business and not one of each invoice
        perform (v_ws.dunning_rules ->> 'levels')::int, (v_ws.dunning_rules ->> 'between_days')::int,
                public.business_now(v_ws.id) at time zone coalesce(nullif(v_ws.timezone, ''), 'UTC');
      end if;
    exception when others then
      if p_workspace_id is not null or public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('business', v_ws.id::text, sqlstate);
      continue;
    end;
    select id into v_owner from public.members
      where workspace_id = v_ws.id and is_owner and status = 'active'
      limit 1;
    if v_owner is null then continue; end if;
    -- asked before an invoice is held: the clock first, then rows
    perform public.business_now(v_ws.id);

    for v_inv in
      select i.id, i.number, i.member_id, i.issued_at, i.currency
        from public.invoices i
       where i.workspace_id = v_ws.id
         and i.voided_at is null
         and i.total_cents > 0
         and i.settled_by_invoice_id is null
    loop
      begin
        -- the same lock as the manual path, per invoice; the state is
        -- read after it, so a concurrent sweep sees the level just sent.
        perform 1 from public.invoices where id = v_inv.id for update;
        v_state := public.invoice_dunning_state_core(v_inv.id, public.business_now(v_ws.id));
        if not coalesce((v_state ->> 'automatic_allowed')::boolean, false) then continue; end if;
        v_level := (v_state ->> 'level_due')::int;
        -- one reminder for each stage, also when a date that went back passes the same days again
        continue when exists (select 1 from public.invoice_reminders r where r.invoice_id = v_inv.id and r.level >= v_level);

        insert into public.invoice_reminders (workspace_id, invoice_id, by_name, automatic, level, sent_at)
        values (v_ws.id, v_inv.id, '', true, v_level, public.business_now(v_ws.id))
        returning id into v_reminder_id;
        insert into public.reminder_intents
          (workspace_id, invoice_id, reminder_id, level, origin, collectible_cents, currency)
        values (v_ws.id, v_inv.id, v_reminder_id, v_level, 'automatic',
                (v_state ->> 'collectible_cents')::int, v_inv.currency)
        returning id into v_intent_id;

        insert into public.events
          (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
        values
          (v_ws.id, 'invoice_reminder', 'created', v_owner, v_inv.member_id,
           jsonb_build_object(
             'invoice_id', v_inv.id,
             'number', v_inv.number,
             'level', v_level,
             'levels', (v_state ->> 'levels')::int,
             'amount_cents', (v_state ->> 'collectible_cents')::int,
             'currency', v_inv.currency,
             'issued_at', v_inv.issued_at,
             'due_on', v_state -> 'due_on',
             'phase', v_state ->> 'phase',
             'days_overdue', v_state -> 'days_overdue',
             'intent_id', v_intent_id,
             'automatic', true),
           'applied')
        returning id into v_event_id;

        perform public.reminder_queue_push(v_intent_id, v_event_id);
        v_total := v_total + 1;
      exception when others then
        if p_workspace_id is not null or public.maintenance_run_ends(sqlstate) then raise; end if;
        v_failures := v_failures || public.maintenance_failure('invoice', v_inv.id::text, sqlstate);
      end;
    end loop;
  end loop;
  -- the run of all businesses keeps its record; a person who asks for one business gets the failure itself
  if p_workspace_id is null then
    perform public.maintenance_run_keep('payment-reminders', v_started, v_total, v_failures);
  end if;
  return v_total;
end;
$function$
