-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_supplier_refund_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r public.purchase_supplier_refunds;
begin
  if tg_op = 'UPDATE' then
    raise exception 'a supplier''s refund is never edited, it is taken back' using errcode = 'DKD01';
  end if;
  perform 1 from public.purchase_supplier_credits where id = new.supplier_credit_id for update;
  if new.original_refund_id is not null then
    select * into r from public.purchase_supplier_refunds where id = new.original_refund_id;
    if (r.supplier_credit_id, r.line_id, r.amount_cents, r.received_on)
       is distinct from (new.supplier_credit_id, new.line_id, -new.amount_cents, new.received_on) then
      raise exception 'a taking-back repeats the refund it names' using errcode = 'DKD01';
    end if;
  elsif new.amount_cents > public.purchase_supplier_credit_left(new.supplier_credit_id) then
    raise exception 'a supplier pays back never more than is left of the credit' using errcode = 'DKD01';
  end if;
  return new;
end;
$function$
