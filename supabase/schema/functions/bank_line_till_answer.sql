-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_till_answer(p_line_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', l.id, 'status', public.bank_line_status(l), 'left_cents', public.bank_line_left_cents(l), 'replayed', false)
         || public.bank_line_till_money(l, '[]'::jsonb, false) || public.bank_line_till_cards(l, '[]'::jsonb, false)
    from public.bank_statement_lines l where l.id = p_line_id;
$function$
