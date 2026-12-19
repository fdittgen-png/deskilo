-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.outgoing_payments_guard()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
begin
  if tg_op = 'DELETE' then
    raise exception 'an outgoing payment is never removed; reverse it';
  end if;
  if new.workspace_id is distinct from old.workspace_id
     or new.payee_kind is distinct from old.payee_kind
     or new.payee_member_id is distinct from old.payee_member_id
     or new.payee_supplier_id is distinct from old.payee_supplier_id
     or new.currency is distinct from old.currency
     or new.amount_cents is distinct from old.amount_cents
     or new.method is distinct from old.method
     or new.reported_paid_on is distinct from old.reported_paid_on
     or new.reference is distinct from old.reference
     or new.actor_member_id is distinct from old.actor_member_id
     or new.request_id is distinct from old.request_id then
    raise exception 'an outgoing payment keeps what was reported';
  end if;
  if new.state is distinct from old.state
     and not (old.state = 'reported' and new.state = 'reversed')
     and not (old.state = 'reported' and new.state = 'reconciled'
              and (exists (select 1 from public.bank_statement_lines b
                            where b.outgoing_payment_id = new.id)
                   or exists (select 1 from public.bank_line_payments p
                               where p.outgoing_payment_id = new.id)))
     and not (old.state = 'reconciled' and new.state = 'reported'
              and not exists (select 1 from public.bank_statement_lines b
                               where b.outgoing_payment_id = new.id)
              and not exists (select 1 from public.bank_line_payments p
                               where p.outgoing_payment_id = new.id)
              -- The undo of THIS transaction: an older undo row must not let a
              -- payment reconciled again slip back without a fresh undo.
              and exists (select 1 from public.bank_line_unreconciliations u
                           where u.outgoing_payment_id = new.id
                             and u.created_datetime = now())) then
    raise exception 'an outgoing payment moves only from reported to reversed, or to reconciled by a bank line and back when that line is undone';
  end if;
  return new;
end;
$function$
