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

-- The three answers below are changed where they read the address and nowhere else: who may ask, and the codes they refuse
-- with, stay as the apps in use know them. A place that is not found exactly once stops the migration.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

do $do$
declare
  v_def text;
begin
  -- the page of one invoice
  v_def := pg_get_functiondef('public.invoice_email_state_v1(uuid, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_recipient text;$o$, $n$  v_customer jsonb;
  v_recipient text;$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_recipient := public.invoice_customer_email(p_invoice_id);$o$,
    $n$  v_customer := public.invoice_customer_address(p_invoice_id);
  v_recipient := v_customer ->> 'address';$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$    'sends', coalesce((select jsonb_agg($o$,
    $n$    'address_problem', coalesce(v_customer ->> 'problem', ''),
    'sends', coalesce((select jsonb_agg($n$);
  if v_def is null then raise exception '1424: an anchor of invoice_email_state_v1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the reminder of one invoice
  v_def := pg_get_functiondef('public.reminder_email_target_v1(uuid, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_recipient text;$o$, $n$  v_customer jsonb;
  v_recipient text;$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_recipient := public.invoice_customer_email(p_invoice_id);$o$,
    $n$  v_customer := public.invoice_customer_address(p_invoice_id);
  v_recipient := v_customer ->> 'address';$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$      else '' end);$o$, $n$      else '' end,
    'address_problem', coalesce(v_customer ->> 'problem', ''));$n$);
  if v_def is null then raise exception '1424: an anchor of reminder_email_target_v1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  -- the list of reminders
  v_def := pg_get_functiondef('public.reminder_email_targets_v1(uuid, uuid[])'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$             'last_send', (select $o$,
    $n$             'address_problem', coalesce(x.problem, ''),
             'last_send', (select $n$);
  v_def := pg_temp.anchor_replace(v_def, $o$      cross join lateral (select public.invoice_customer_email(i.id) as email) x$o$,
    $n$      cross join lateral (select a.found ->> 'address' as email, a.found ->> 'problem' as problem
                            from (select public.invoice_customer_address(i.id) as found) a) x$n$);
  if v_def is null then raise exception '1424: an anchor of reminder_email_targets_v1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end $do$;

select public.set_deskilo_schema_version(1424);
