-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_take_back(p_batch take_on_batches, p_rows uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r public.take_on_rows;
  v_ids uuid[];
  v_archived uuid[];
  v_counter uuid;
  v_opened uuid[];
begin
  select array_agg(s.id), array_agg(s.id) filter (where s.archived) into v_ids, v_archived
    from public.take_on_standing(p_batch.kind, (select array_agg(x.record_id) from public.take_on_rows x where x.id = any (p_rows))) s;
  for r in select * from public.take_on_rows where id = any (p_rows) order by line loop
    v_counter := null;
    if r.record_id = any (v_ids) and (r.record_id = any (v_archived)) is not true then
      case p_batch.kind
        when 'customers' then
          perform public.billing_customer_archive_v1(r.workspace_id, r.record_id, true,
            (select p.revision from public.billing_parties p where p.member_id = r.record_id));
        when 'suppliers' then perform public.set_supplier_status(r.record_id, 'archived');
        -- the app switches an item off by this column too; take_on_guard has asked for the right
        when 'items' then update public.services set active = false where id = r.record_id;
        when 'stock' then v_counter := public.take_on_counter(r);
      end case;
    end if;
    update public.take_on_rows
       set verdict = null, record_id = null, applied_at = null, remarks = case when data is not null then '[]'::jsonb end,
           former_id = r.record_id, taken_back_at = now(), counter_id = v_counter,
           undone_ids = case when v_counter is null then undone_ids else undone_ids || array[r.record_id, v_counter] end
     where id = r.id;
  end loop;
  with opened as (
    update public.take_on_rows set verdict = null, record_id = null
     where verdict = 'known' and record_id = any (v_ids) returning batch_id
  )
  select array_agg(distinct batch_id) into v_opened from opened;
  update public.take_on_batches set state = 'applying' where id = any (v_opened) and state = 'applied';
end;
$function$
