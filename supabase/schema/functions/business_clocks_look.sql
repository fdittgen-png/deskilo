-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_clocks_look()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_known text;
begin
  select coalesce(string_agg(c.workspace_id::text || '=?', '|'), '-') into v_known from public.workspace_clocks c where c.chosen_at is not null;
  perform set_config('deskilo.clock', v_known, true);
  return v_known;
end
$function$
