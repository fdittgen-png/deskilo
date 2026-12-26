-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Invoices and reminders by e-mail go to the address on the customer's billing record.
--
-- The address was read from the account alone, so a customer who was entered for invoices, or a member the business
-- manages without an account, had none although it is typed and printed on the invoice.
--   * invoice_customer_address answers the address of an invoice's customer, or what is typed instead of one. The order is
--     the one of the document itself: billing record, account, managed identity.
--   * invoice_customer_email answers the address of it, so everything that sends goes there without a change of its own.
--   * the page of the invoice, the reminder and the list of reminders carry one key more, address_problem: what is typed
--     when it cannot be an address. The reason stays no_address, the one every app knows.
-- Nothing is sent because of this file, and an e-mail that left keeps the address it went to.

-- the customer's address of invoice [p_invoice_id] and, when the field that counts holds something that is no address, that
-- text as the problem: it is never passed over in silence for the next source. An empty field is: the account answers for
-- the billing record, and the managed identity where there is no account.
create or replace function public.invoice_customer_address(p_invoice_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with typed as (
    select coalesce(nullif(btrim(b.email), ''),
                    case when m.user_id is not null then nullif(btrim(p.email), '')
                         else nullif(btrim(mi.identity ->> 'email'), '') end) as email
      from public.invoices i
      join public.members m on m.id = i.member_id
      left join public.billing_parties b on b.member_id = m.id and b.workspace_id = i.workspace_id
      left join public.profiles p on p.id = m.user_id
      left join public.managed_identities mi on mi.member_id = m.id and mi.workspace_id = i.workspace_id
     where i.id = p_invoice_id
  ), judged as (
    select t.email, t.email ~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$'
                    and t.email !~ '[\r\n]' as fits
      from typed t
  )
  select jsonb_build_object('address', case when j.fits then j.email end,
                            'problem', case when not j.fits then j.email end)
    from judged j
$fn$;
revoke execute on function public.invoice_customer_address(uuid) from public, anon, authenticated;

-- the address an e-mail about invoice [p_invoice_id] goes to; null when there is none
-- restates 0726: 1 of 4 lines change
create or replace function public.invoice_customer_email(p_invoice_id uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select public.invoice_customer_address(p_invoice_id) ->> 'address'
$fn$;
revoke execute on function public.invoice_customer_email(uuid) from public, anon, authenticated;

-- restates 0730: 4 of 41 lines change
CREATE OR REPLACE FUNCTION public.invoice_email_state_v1(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_customer jsonb;
  v_recipient text;
  v_on boolean;
  v_sender boolean;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into v_invoice from public.invoices
   where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_invoice.id is null then raise exception 'unknown invoice' using errcode = '22023'; end if;
  v_on := public.feature_effective(p_workspace_id, 'invoiceEmail');
  v_sender := exists (select 1 from public.purchase_order_mail_settings m
                       where m.workspace_id = p_workspace_id and m.has_api_key);
  v_customer := public.invoice_customer_address(p_invoice_id);
  v_recipient := v_customer ->> 'address';
  return jsonb_build_object(
    'available', v_on and v_sender and v_recipient is not null and v_invoice.voided_at is null,
    'recipient', coalesce(v_recipient, ''),
    'reason', case
      when not v_on then 'feature_off'
      when v_invoice.voided_at is not null then 'voided'
      when v_recipient is null then 'no_address'
      when not v_sender then 'sender_not_configured'
      else '' end,
    'address_problem', coalesce(v_customer ->> 'problem', ''),
    'sends', coalesce((select jsonb_agg(public.invoice_email_send_json(s.id)
                                        order by s.created_datetime desc, s.id)
                         from public.invoice_email_sends s
                        where s.invoice_id = p_invoice_id), '[]'::jsonb));
end;
$function$;
revoke execute on function public.invoice_email_state_v1(uuid, uuid) from public, anon;

-- restates 0726: 5 of 37 lines change
CREATE OR REPLACE FUNCTION public.reminder_email_target_v1(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_customer jsonb;
  v_recipient text;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into v_invoice from public.invoices
   where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_invoice.id is null then raise exception 'unknown invoice' using errcode = '22023'; end if;
  v_customer := public.invoice_customer_address(p_invoice_id);
  v_recipient := v_customer ->> 'address';
  return jsonb_build_object(
    'available', public.feature_effective(p_workspace_id, 'reminderEmail')
                 and v_recipient is not null
                 and exists (select 1 from public.purchase_order_mail_settings m
                              where m.workspace_id = p_workspace_id and m.has_api_key),
    'recipient', coalesce(v_recipient, ''),
    'reason', case
      when not public.feature_effective(p_workspace_id, 'reminderEmail') then 'feature_off'
      when v_recipient is null then 'no_address'
      when not exists (select 1 from public.purchase_order_mail_settings m
                        where m.workspace_id = p_workspace_id and m.has_api_key) then 'sender_not_configured'
      else '' end,
    'address_problem', coalesce(v_customer ->> 'problem', ''));
end;
$function$;
revoke execute on function public.reminder_email_target_v1(uuid, uuid) from public, anon;

-- restates 0728: 3 of 43 lines change
CREATE OR REPLACE FUNCTION public.reminder_email_targets_v1(p_workspace_id uuid, p_invoice_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_on boolean;
  v_sender boolean;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  v_on := public.feature_effective(p_workspace_id, 'reminderEmail');
  v_sender := exists (select 1 from public.purchase_order_mail_settings m
                       where m.workspace_id = p_workspace_id and m.has_api_key);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'invoice_id', i.id,
             'available', v_on and v_sender and x.email is not null,
             'recipient', coalesce(x.email, ''),
             'reason', case
               when not v_on then 'feature_off'
               when x.email is null then 'no_address'
               when not v_sender then 'sender_not_configured'
               else '' end,
             'address_problem', coalesce(x.problem, ''),
             'last_send', (select public.reminder_email_send_json(s.id)
                             from public.reminder_email_sends s
                            where s.invoice_id = i.id
                            order by s.created_datetime desc, s.id
                            limit 1))
           order by i.id)
      from public.invoices i
      cross join lateral (select a.found ->> 'address' as email, a.found ->> 'problem' as problem
                            from (select public.invoice_customer_address(i.id) as found) a) x
     where i.workspace_id = p_workspace_id
       and i.id = any(coalesce(p_invoice_ids, '{}'::uuid[]))), '[]'::jsonb);
end;
$function$;
revoke execute on function public.reminder_email_targets_v1(uuid, uuid[]) from public, anon;

select public.set_deskilo_schema_version(1424);
