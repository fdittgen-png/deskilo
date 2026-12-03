-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_vat_amounts(p_workspace_id uuid, p_receipt_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('vat_rate', public.counter_tse_vat_rate(r.vat_percent),
                                               'amount', public.counter_tse_amount(r.gross)) order by r.vat_percent desc), '[]'::jsonb)
    from (select coalesce((x.frozen ->> 'vat_percent')::numeric, 0) vat_percent, sum(x.gross_minor)::bigint gross
            from public.counter_receipt_lines x where x.workspace_id = p_workspace_id and x.receipt_id = p_receipt_id
           group by 1) r
$function$
