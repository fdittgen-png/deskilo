-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.quote_deposit_split(p_frozen_lines jsonb, p_draft_lines jsonb, p_amount bigint)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select public.quote_deposit_split_left(p_frozen_lines, p_draft_lines, p_amount, '[]'::jsonb)
$function$
