-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_answer(p_batch uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.take_on_batches b set counts = c.counts
    from (select jsonb_build_object('rows', count(*), 'accepted', count(*) filter (where r.verdict = 'accepted'),
                   'refused', count(*) filter (where r.verdict = 'refused'),
                   'known', count(*) filter (where r.verdict = 'known')) counts,
                 count(*) filter (where r.verdict is null) unchecked,
                 count(*) filter (where r.verdict = 'accepted' and r.record_id is null) unwritten,
                 count(*) filter (where r.verdict = 'accepted' and r.record_id is not null) written
            from public.take_on_rows r where r.batch_id = p_batch) c
   where b.id = p_batch
  returning jsonb_build_object('batch_id', b.id, 'kind', b.kind, 'file_name', b.file_name, 'state', b.state,
                               'counts', b.counts, 'left', c.unchecked, 'to_write', c.unwritten, 'written', c.written)
    -- items without a price come in as not for sale: how many, and the first three by name
    || case when b.kind <> 'items' then '{}'::jsonb else
         (select jsonb_build_object('not_for_sale', jsonb_build_object('count', count(*),
                   'names', coalesce(jsonb_agg(x.name order by x.line) filter (where x.n <= 3), '[]'::jsonb)))
            from (select btrim(coalesce(r.data ->> 'name', '')) name, r.line, row_number() over (order by r.line) n
                    from public.take_on_rows r
                   where r.batch_id = b.id and r.verdict = 'accepted' and r.data is not null
                     and btrim(coalesce(r.data ->> 'price', '')) = '') x) end;
$function$
