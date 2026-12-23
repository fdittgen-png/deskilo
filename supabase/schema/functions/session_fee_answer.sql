-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_answer(p_statement_id uuid, p_answer text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('answer', p_answer, 'statement', public.session_fee_statement_json(t))
    from public.session_fee_statements t where t.id = p_statement_id;
$function$
