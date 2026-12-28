-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_free_mark(p_abroad jsonb, p_answer text, p_to text, p_delivered date, p_issued date)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('kind', substr(p_answer, 6), 'from', p_abroad ->> 'from_country', 'to', p_to,
                            'sender', p_abroad #>> '{sale,sender}', 'delivered_on', p_delivered)
         || case when p_answer = 'free_union' then jsonb_build_object('day',
                   least(p_issued, public.goods_union_last_day(p_abroad ->> 'seller_country', p_delivered))) else '{}'::jsonb end;
$function$
