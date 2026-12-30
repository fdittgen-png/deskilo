-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reminder_email_record(p_send uuid, p_evidence text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_send public.reminder_email_sends;
  v_invoice public.invoices;
  v_actor_name text;
  v_state jsonb;
  v_reminder_id uuid;
  v_event_id uuid;
begin
  select * into v_send from public.reminder_email_sends where id = p_send;
  select * into v_invoice from public.invoices where id = v_send.invoice_id;
  select coalesce(p.display_name, '') into v_actor_name
    from public.members m join public.profiles p on p.id = m.user_id
   where m.id = v_send.actor_member_id;
  -- One level served is one reminder: a share or the sweep that recorded
  -- this level after the attempt opened already counted it. The e-mail's
  -- own evidence row stays; no second reminder, event or push. (The
  -- intent's reminder_id stays empty: a reminder has one intent.)
  if (select count(*) from public.invoice_reminders r
       where r.invoice_id = v_send.invoice_id and r.level = v_send.level) > v_send.served_before then
    update public.reminder_intents set status = p_evidence where id = v_send.intent_id;
    return;
  end if;
  v_state := public.invoice_dunning_state_core(v_send.invoice_id, public.business_now(v_send.workspace_id));
  insert into public.invoice_reminders (workspace_id, invoice_id, by_name, automatic, level)
  values (v_send.workspace_id, v_send.invoice_id, coalesce(v_actor_name, ''), false, v_send.level)
  returning id into v_reminder_id;
  update public.reminder_intents set reminder_id = v_reminder_id, status = p_evidence
   where id = v_send.intent_id;
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values
    (v_send.workspace_id, 'invoice_reminder', 'created', v_send.actor_member_id,
     v_invoice.member_id,
     jsonb_build_object(
       'invoice_id', v_invoice.id,
       'number', v_invoice.number,
       'level', v_send.level,
       'levels', (v_state ->> 'levels')::int,
       'amount_cents', (v_state ->> 'collectible_cents')::int,
       'currency', v_invoice.currency,
       'issued_at', v_invoice.issued_at,
       'due_on', v_state -> 'due_on',
       'phase', v_state ->> 'phase',
       'days_overdue', v_state -> 'days_overdue',
       'intent_id', v_send.intent_id,
       'channel', 'email',
       'automatic', false),
     'applied')
  returning id into v_event_id;
  perform public.reminder_queue_push(v_send.intent_id, v_event_id);
  -- The e-mail's evidence is the stronger statement; a push outcome does
  -- not overwrite it.
  update public.reminder_intents set status = p_evidence where id = v_send.intent_id;
end;
$function$
