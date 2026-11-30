-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.field_answer_is_personal(p_member_id uuid)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  -- An answer is stored against a membership. A membership is a person,
  -- so the answer is about that person; the question's own switch does
  -- not enter into it.
  select p_member_id is not null;
$function$
