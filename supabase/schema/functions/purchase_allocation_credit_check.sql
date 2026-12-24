-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_allocation_credit_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.purchase_supplier_credits;
  v_most bigint;
begin
  if new.credit_document_id is null then return new; end if;
  perform 1 from public.purchase_documents where id = new.credit_document_id for update;
  if new.supplier_credit_id is not null then
    select * into c from public.purchase_supplier_credits where id = new.supplier_credit_id for update;
    if c.credit_document_id is distinct from new.credit_document_id then
      raise exception 'the credit is of another credit note' using errcode = 'DKD01';
    end if;
    v_most := public.purchase_supplier_credit_left(c.id);
  else
    select coalesce(sum(l.gross_cents), 0) into v_most from public.purchase_lines l where l.purchase_id = new.credit_document_id;
    v_most := v_most - coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a
                                  where a.credit_document_id = new.credit_document_id), 0);
  end if;
  if new.amount_cents > v_most then
    raise exception 'a credit note settles never more than its amount in all' using errcode = 'DKD01';
  end if;
  return new;
end;
$function$
