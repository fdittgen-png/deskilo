-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_way_sender(p_header jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when t is null then s when s is null then case when jsonb_array_length(t) = 1 then t ->> 0 end when t ? s then s end
    from (select nullif(p_header #>> '{goods_way,sender}', '') s, public.delivery_terms() -> (p_header #>> '{delivery_term,code}') t) x;
$function$
