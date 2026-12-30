-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_to_clarify(l bank_statement_lines)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('note', c.note, 'day', public.book_local_day(c.workspace_id, coalesce(c.happened_at, c.created_datetime)),
                            'by', public.bank_line_by_name(c.actor_member_id))
    from public.bank_line_closures c
   where c.id = l.clarify_id and l.state = 'open' and public.bank_line_left_cents(l) > 0;
$function$
