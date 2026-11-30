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
begin
  if auth.uid() is not null then
    if p_workspace_id is null then
      raise exception 'workspace required';
    end if;
    if not public.has_permission(p_workspace_id, 'issueInvoices') then
      raise exception 'not an admin of this workspace' using errcode = 'DKN01';
    end if;
  end if;

  for v_ws in
    select w.id
      from public.workspaces w
     where (p_workspace_id is null or w.id = p_workspace_id)
       and public.feature_effective_in(w.feature_flags, 'paymentReminders')
       -- #1913: automation is an explicit owner choice, never a default.
       and coalesce((w.dunning_rules ->> 'automatic')::boolean, false)
  loop
    select id into v_owner from public.members
      where workspace_id = v_ws.id and is_owner and status = 'active'
      limit 1;
    if v_owner is null then continue; end if;

    for v_inv in
      select i.id, i.number, i.member_id, i.issued_at, i.currency
        from public.invoices i
       where i.workspace_id = v_ws.id
         and i.voided_at is null
         and i.total_cents > 0
         and i.settled_by_invoice_id is null
    loop
      -- #926: same lock as the manual path, per invoice; the state is
      -- read after it, so a concurrent sweep sees the level just sent.
      perform 1 from public.invoices where id = v_inv.id for update;
      v_state := public.invoice_dunning_state_core(v_inv.id, now());
      if not coalesce((v_state ->> 'automatic_allowed')::boolean, false) then continue; end if;
      v_level := (v_state ->> 'level_due')::int;

      insert into public.invoice_reminders (workspace_id, invoice_id, by_name, automatic, level)
      values (v_ws.id, v_inv.id, '', true, v_level)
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
    end loop;
  end loop;
  return v_total;
end;
$function$
