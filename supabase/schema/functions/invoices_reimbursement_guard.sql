-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoices_reimbursement_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_expected bigint;
  v_actual bigint;
begin
  if new.voided_at is not null or new.period is null
     or new.kind not in ('full', 'usage') then
    return new;
  end if;
  if not exists (select 1 from public.ledger_entries r
                  where r.member_id = new.member_id and r.period = new.period
                    and r.category = 'reimbursement') then
    return new;
  end if;
  select coalesce(sum(greatest(le.amount_cents - public.purchase_credit_paid(le.id)
                                      - public.payment_used_cents(le.id), 0)), 0)
    into v_expected
    from public.ledger_entries le
   where le.member_id = new.member_id and le.period = new.period
     and le.kind = 'credit' and le.category = 'expense';
  select coalesce(sum(-(x ->> 'amount_cents')::bigint), 0) into v_actual
    from jsonb_array_elements(new.lines) x
   where x ->> 'kind' = 'expense' and jsonb_typeof(x -> 'amount_cents') = 'number';
  if v_actual <> 0 and v_expected <> v_actual then
    raise exception 'the member account changed while the invoice was being issued; issue it again';
  end if;
  return new;
end;
$function$
