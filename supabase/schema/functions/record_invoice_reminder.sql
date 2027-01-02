-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_invoice_reminder(p_invoice_id uuid, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_actor public.members;
  v_actor_name text;
  v_state jsonb;
  v_level int;
  v_event_id uuid;
  v_reminder_id uuid;
  v_intent_id uuid;
begin
  select * into v_invoice from public.invoices where id = p_invoice_id;
  if v_invoice.id is null then perform public.refuse('DKN04', null, 'not a member'); end if;
  v_actor := public.issuing_member(v_invoice.workspace_id);
  if p_request_id is not null
     and public.command_request_begin(v_invoice.workspace_id, p_request_id, 'record_invoice_reminder',
           md5(jsonb_build_array(auth.uid(), p_invoice_id)::text)) is not null then
    return;
  end if;
  if v_invoice.voided_at is not null then
    raise exception 'invoice is voided' using errcode = 'DKI03';
  end if;
  if v_invoice.settled_by_invoice_id is not null then
    perform public.refuse('DKI04', null, 'invoice is settled');
  end if;
  select coalesce(display_name, '') into v_actor_name
    from public.profiles where id = v_actor.user_id;
  -- #926: the invoice row lock makes state -> level -> insert atomic
  -- against a concurrent sweep or a second admin; the state is read
  -- AFTER the lock, so a payment or hold that arrived meanwhile wins.
  perform 1 from public.invoices where id = p_invoice_id for update;
  v_state := public.invoice_dunning_state_core(p_invoice_id, public.business_now(v_invoice.workspace_id));
  if (v_state ->> 'collectible_cents')::int = 0 then
    perform public.refuse('DKI06', '{"reason": "nothing_due"}'::jsonb, 'nothing is outstanding on this invoice');
  end if;
  if v_state ->> 'hold' is null and public.customer_owes_nothing(p_invoice_id, public.business_now(v_invoice.workspace_id)) then
    v_state := v_state || '{"hold": "in_credit"}';
  end if;
  if v_state ->> 'hold' in ('dispute', 'identity_error', 'insolvency', 'other', 'mixed_currency', 'pending_payment', 'in_credit') then
    perform public.refuse('DKI06', jsonb_build_object('reason', 'held', 'hold', v_state ->> 'hold'), 'this invoice is on hold');
  end if;
  v_level := least((v_state ->> 'reminders_sent')::int + 1, (v_state ->> 'levels')::int);
  insert into public.invoice_reminders
    (workspace_id, invoice_id, by_name, automatic, level)
  values (v_invoice.workspace_id, p_invoice_id, v_actor_name, false, v_level)
  returning id into v_reminder_id;
  insert into public.reminder_intents
    (workspace_id, invoice_id, reminder_id, level, origin, status, collectible_cents, currency)
  values (v_invoice.workspace_id, p_invoice_id, v_reminder_id, v_level, 'manual',
          'declared_delivered', (v_state ->> 'collectible_cents')::int, v_invoice.currency)
  returning id into v_intent_id;
  insert into public.reminder_attempts (workspace_id, intent_id, channel, outcome, detail)
  values (v_invoice.workspace_id, v_intent_id, 'share', 'declared_delivered',
          'the sender confirmed the share sheet completed; not a receipt');
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values
    (v_invoice.workspace_id, 'invoice_reminder', 'created', v_actor.id,
     v_invoice.member_id,
     jsonb_build_object(
       'invoice_id', v_invoice.id,
       'number', v_invoice.number,
       'level', v_level,
       'levels', (v_state ->> 'levels')::int,
       'amount_cents', (v_state ->> 'collectible_cents')::int,
       'currency', v_invoice.currency,
       'issued_at', v_invoice.issued_at,
       'due_on', v_state -> 'due_on',
       'phase', v_state ->> 'phase',
       'days_overdue', v_state -> 'days_overdue',
       'intent_id', v_intent_id,
       'automatic', false),
     'applied')
  returning id into v_event_id;
  perform public.reminder_queue_push(v_intent_id, v_event_id);
  -- The share declaration is the stronger statement; a push outcome does
  -- not overwrite it.
  update public.reminder_intents set status = 'declared_delivered' where id = v_intent_id;
  if p_request_id is not null then
    perform public.command_request_end(v_invoice.workspace_id, p_request_id, jsonb_build_object('reminder_id', v_reminder_id, 'level', v_level));
  end if;
end;
$function$
