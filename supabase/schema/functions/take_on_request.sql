-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_request(p_row take_on_rows, p_step text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_row.former_id is null and p_step = '' then p_row.id
              else md5(concat_ws(':', p_row.id, p_row.former_id, p_step))::uuid end;
$function$
