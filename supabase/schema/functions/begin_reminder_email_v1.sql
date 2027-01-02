-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.begin_reminder_email_v1(p_workspace_id uuid, p_invoice_id uuid, p_level integer, p_language text, p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_invoice public.invoices;
  v_send public.reminder_email_sends;
  v_state jsonb;
  v_level int;
  v_recipient text;
  v_replaced boolean;
  v_intent_id uuid;
  -- A technical bound, not a business value: far beyond any live attempt;
  -- resolve_reminder_email_v1 decides by hand after the same bound.
  c_stuck constant interval := interval '10 minutes';
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  begin
    v_actor := public.issuing_member(p_workspace_id);
  exception when others then
    raise exception 'not allowed' using errcode = '42501';
  end;
  if p_attempt_id is null then raise exception 'an attempt id is required' using errcode = '22023'; end if;
  select * into v_send from public.reminder_email_sends where id = p_attempt_id;
  if v_send.id is not null then
    if v_send.workspace_id <> p_workspace_id or v_send.invoice_id <> p_invoice_id then
      raise exception 'this attempt id was already used for another invoice' using errcode = '22023';
    end if;
    -- A replay: sendable only while it is pending and younger than the
    -- bound after which a person decides it.
    return public.reminder_email_send_json(v_send.id) || jsonb_build_object(
      'opened', false,
      'sendable', v_send.state = 'pending' and v_send.created_datetime >= now() - c_stuck); -- real time: how long a sending may take
  end if;
  if not public.feature_effective(p_workspace_id, 'reminderEmail') then
    raise exception 'reminders by e-mail are off in this space' using errcode = '42501';
  end if;
  if coalesce(p_language, '') not in ('en', 'fr', 'de', 'es', 'it') then
    raise exception 'the letter names no language' using errcode = '22023';
  end if;
  select * into v_invoice from public.invoices
   where id = p_invoice_id and workspace_id = p_workspace_id for update;
  if v_invoice.id is null then raise exception 'unknown invoice' using errcode = '22023'; end if;
  if v_invoice.voided_at is not null then raise exception 'invoice is voided' using errcode = '22023'; end if;
  if v_invoice.settled_by_invoice_id is not null then
    raise exception 'invoice is settled' using errcode = '22023';
  end if;
  -- The state is read after the row lock, as the shared reminder does (#926).
  v_state := public.invoice_dunning_state_core(p_invoice_id, public.business_now(p_workspace_id));
  if (v_state ->> 'collectible_cents')::int = 0 then
    raise exception 'nothing is outstanding on this invoice' using errcode = '22023';
  end if;
  if v_state ->> 'hold' is null and public.customer_owes_nothing(p_invoice_id, public.business_now(p_workspace_id)) then
    v_state := v_state || '{"hold": "in_credit"}';
  end if;
  if v_state ->> 'hold' in ('dispute', 'identity_error', 'insolvency', 'other', 'mixed_currency', 'pending_payment', 'in_credit') then
    raise exception 'this invoice is on hold: %', v_state ->> 'hold' using errcode = '22023';
  end if;
  v_level := least((v_state ->> 'reminders_sent')::int + 1, (v_state ->> 'levels')::int);
  if v_level <> coalesce(p_level, -1) then
    raise exception 'the reminder level changed' using errcode = '40001';
  end if;
  select o.address, o.replaced into v_recipient, v_replaced
    from public.outgoing_recipient(p_workspace_id, public.invoice_customer_email(p_invoice_id)) o;
  if v_recipient is null then
    raise exception 'the customer has no e-mail address on file' using errcode = '22023';
  end if;
  if not exists (select 1 from public.purchase_order_mail_settings m
                  where m.workspace_id = p_workspace_id and m.has_api_key) then
    raise exception 'this business has not configured how it sends e-mail' using errcode = '22023';
  end if;
  if exists (select 1 from public.reminder_email_sends s
              where s.invoice_id = p_invoice_id and s.state in ('pending', 'unconfirmed')) then
    raise exception 'an earlier e-mail of this reminder has no confirmed outcome: check before sending again'
      using errcode = '55000';
  end if;
  if exists (select 1 from public.reminder_email_sends s
              where s.invoice_id = p_invoice_id and s.level = v_level
                and s.state in ('accepted', 'delivered')) then
    raise exception 'this reminder level was already e-mailed' using errcode = '55000';
  end if;
  insert into public.reminder_intents
    (workspace_id, invoice_id, level, origin, status, collectible_cents, currency)
  values (p_workspace_id, p_invoice_id, v_level, 'manual', 'prepared',
          (v_state ->> 'collectible_cents')::int, v_invoice.currency)
  returning id into v_intent_id;
  insert into public.reminder_email_sends
    (id, workspace_id, invoice_id, intent_id, level, recipient, recipient_replaced, language, served_before, actor_member_id)
  values (p_attempt_id, p_workspace_id, p_invoice_id, v_intent_id, v_level, v_recipient, v_replaced, p_language,
          (select count(*) from public.invoice_reminders r
            where r.invoice_id = p_invoice_id and r.level = v_level),
          v_actor.id)
  returning * into v_send;
  return public.reminder_email_send_json(v_send.id)
    || jsonb_build_object('opened', true, 'sendable', true);
end;
$function$
