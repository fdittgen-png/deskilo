-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_entries_json(p_line_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', e.id, 'kind', case when e.direction in ('income', 'own') then e.direction when l.amount_cents > 0 then 'fee' else 'cost' end,
           'category_id', e.category_id, 'category_code', c.code, 'category', e.category,
           'amount_cents', e.amount_cents, 'vat_percent', e.vat_percent, 'tax_cents', e.tax_cents,
           'deductible_cents', e.deductible_cents, 'day', e.entry_day, 'note', e.note,
           'by', public.bank_line_by_name(e.actor_member_id)) order by e.created_datetime, e.id), '[]'::jsonb)
    from public.bank_line_entries_of(p_line_id) e
    join public.bank_statement_lines l on l.id = e.line_id
    left join public.expense_categories c on c.id = e.category_id;
$function$
