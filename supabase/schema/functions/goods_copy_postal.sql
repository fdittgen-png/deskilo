-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_copy_postal(p_copy jsonb, p_town text, p_postal text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when c.town = '' or c.town = lower(regexp_replace(coalesce(p_town, ''), '\s', '', 'g')) then p_postal end
    from (select lower(regexp_replace(coalesce(p_copy ->> 'city', ''), '\s', '', 'g')) town) c;
$function$
