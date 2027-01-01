-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_receipt_range(p_receipts uuid[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('count', count(*),
                            'first', (array_agg(r.number order by r.began, r.key collate "C"))[1],
                            'last', (array_agg(r.number order by r.ended desc, r.key collate "C" desc))[1])
    from (select x.number, public.document_number_key(x.number) as key,
                 min(x.finalized_at) over series as began, max(x.finalized_at) over series as ended
            from public.counter_receipts x where x.id = any (p_receipts)
          window series as (partition by regexp_replace(x.number, '[0-9]+', '#', 'g'))) r;
$function$
