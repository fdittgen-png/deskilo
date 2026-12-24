-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_check_rates(p_purchase_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
