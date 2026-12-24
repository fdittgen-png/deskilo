-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one check of submit_purchase_v1 and apply_supplier_credit_note_v1 refuses less; no name, argument or answer changes)
--
-- A supplier's bill or credit note with VAT and without a rate is sent, approved and applied. The return names it until
-- its tax is stated.

-- Refuses a supplier's document with a line whose tax does not follow from its rate, naming the first such line. A line
-- without a rate is left to whoever states its tax later. A rate of 0 is a rate, and a tax beside it contradicts it.
-- restates 1334
create or replace function public.purchase_check_rates(p_purchase_id uuid)
returns void language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_line int;
begin
  select min(l.line_no) into v_line from public.purchase_lines l
   where l.purchase_id = p_purchase_id and l.tax_rate_percent is not null
     and public.purchase_tax_off_rate(l.gross_cents, l.tax_rate_percent, l.tax_cents);
  if v_line is not null then
    perform public.refuse('DKG11', jsonb_build_object('field', format('lines[%s].tax_cents', v_line - 1), 'line_no', v_line,
      'reason', 'not_the_rate'), 'the tax of a line does not follow from its rate');
  end if;
end;
$function$;
revoke execute on function public.purchase_check_rates(uuid) from public, anon, authenticated;

select public.set_deskilo_schema_version(1340);
