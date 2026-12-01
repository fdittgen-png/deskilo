-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.message_mentions_within(p_body text, p_allowed uuid[])
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_body text := p_body;
  v_id uuid;
begin
  foreach v_id in array public.message_mention_ids(p_body) loop
    if not (v_id = any(coalesce(p_allowed, '{}'::uuid[]))) then
      v_body := regexp_replace(
        v_body, '\[at:' || v_id::text || '\|([^\]]*)\]', '@\1', 'gi');
    end if;
  end loop;
  return v_body;
end;
$function$
