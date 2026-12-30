-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_lines_asked(p_receipt_id uuid, p_currency text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return (select jsonb_build_object(
      'lines', coalesce(jsonb_agg(jsonb_build_object('input', x.frozen -> 'input', 'line', x.frozen - 'input', 'item_id', x.item_id,
                                                     'variant_id', x.variant_id) order by x.line_no), '[]'::jsonb),
      'missing', '[]'::jsonb,
      'tax_point', max(x.frozen #>> '{commercial,tax_facts,tax_point}'),
      'totals', jsonb_build_object('net_minor', coalesce(sum(x.net_minor), 0)::text, 'tax_minor', coalesce(sum(x.tax_minor), 0)::text,
                                   'gross_minor', coalesce(sum(x.gross_minor), 0)::text, 'currency', p_currency))
    from public.counter_receipt_lines x where x.receipt_id = p_receipt_id);
end;
$function$
