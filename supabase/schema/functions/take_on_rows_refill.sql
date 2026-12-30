-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_rows_refill(p_batch take_on_batches, p_rows jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_batch.state in ('undoing', 'undone') then
    update public.take_on_rows set data = null where batch_id = p_batch.id and record_id is null;
    update public.take_on_batches set state = 'staged' where id = p_batch.id;
  end if;
  if not exists (select 1 from public.take_on_rows where batch_id = p_batch.id and data is null and record_id is null) then
    return;
  end if;
  perform public.take_on_file_guard(p_batch.workspace_id, p_batch.kind, p_rows);
  if jsonb_array_length(p_rows) = (select count(*) from public.take_on_rows where batch_id = p_batch.id) then
    perform public.take_on_rows_store(p_batch, p_rows);
  end if;
  if exists (select 1 from public.take_on_rows where batch_id = p_batch.id and data is null and record_id is null) then
    perform public.refuse('DKG11', '{"field": "rows", "reason": "other_file"}'::jsonb,
      'these are not the lines the file with this fingerprint had');
  end if;
  update public.take_on_batches
     set brought_at = public.business_now(p_batch.workspace_id), emptied_at = null, state = case state when 'applied' then 'applying' else state end
   where id = p_batch.id;
end;
$function$
