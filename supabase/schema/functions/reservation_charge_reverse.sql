-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_charge_reverse(p_charge uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.reservation_charges;
  v_day date;
  v_credit uuid;
  v_facts jsonb;
begin
  -- the row is read under its lock: an invoice issued meanwhile is seen
  select * into c from public.reservation_charges where id = p_charge and reversed_at is null for update;
  if c.id is null or c.invoice_id is not null then return; end if;
  select le.occurred_on, le.text_facts into v_day, v_facts
    from public.ledger_entries le where le.id = c.ledger_charge_id;
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, vat_percent,
     text_facts)
  values (c.workspace_id, c.member_id, 'credit', 'adjustment', c.amount_cents,
          'Cancelled: ' || c.description, c.period, v_day, c.vat_percent,
          -- the cancelled charge, as its own facts said it
          case when v_facts is null then null
               else jsonb_build_object('kind', 'cancelled', 'version', 1,
                                       'values', jsonb_build_object('of', v_facts)) end)
  returning id into v_credit;
  update public.reservation_charges
     set ledger_reversal_id = v_credit, reversed_at = public.business_now(c.workspace_id)
   where id = c.id;
end;
$function$
