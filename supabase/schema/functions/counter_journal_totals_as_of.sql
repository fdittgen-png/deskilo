-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_totals_as_of(p_workspace_id uuid, p_streams jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('stream', t.stream, 'currency', t.currency, 'sales_minor', t.sales,
                                               'corrections_minor', t.corrections, 'receipts', t.receipts)
                            order by t.stream, t.currency), '[]'::jsonb)
    from (select e.stream, e.body::jsonb ->> 'currency' currency,
                 sum(case when e.kind = 'receipt' then greatest((e.body::jsonb ->> 'total_minor')::bigint, 0) else 0 end) sales,
                 sum(case when e.kind = 'correction' then abs((e.body::jsonb ->> 'total_minor')::bigint) else 0 end) corrections,
                 count(*) receipts
            from public.counter_journal_entries e
            join jsonb_each(coalesce(p_streams, '{}'::jsonb)) b on b.key = e.stream
           where e.workspace_id = p_workspace_id and e.kind in ('receipt', 'correction')
             and e.position <= (b.value #>> '{end,position}')::bigint
           group by 1, 2) t
$function$
