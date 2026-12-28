-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_link_ok(p_link text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
-- after the code any query of plain name=value pairs is taken, at most 200 characters of it: which names WhatsApp appends is its own choice
  select coalesce(p_link ~ '^https://chat\.whatsapp\.com/(invite/)?[A-Za-z0-9_-]{4,64}/?(\?[A-Za-z0-9._%-]+=[A-Za-z0-9._%-]*(&[A-Za-z0-9._%-]+=[A-Za-z0-9._%-]*)*)?$'
                  and char_length(split_part(p_link, '?', 2)) <= 200, false)
$function$
