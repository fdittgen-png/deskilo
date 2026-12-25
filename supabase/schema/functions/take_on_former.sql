-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_former(p_workspace uuid, p_kind text, p_keys text[])
 RETURNS TABLE(key text, record_id uuid, archived boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with had as (
    select r.key, r.former_id, r.taken_back_at, r.id
      from public.take_on_rows r join public.take_on_batches b on b.id = r.batch_id
     where r.workspace_id = p_workspace and b.kind = p_kind and p_kind <> 'stock'
       and r.former_id is not null and r.key = any (p_keys)
  )
  select distinct on (h.key) h.key, s.id, s.archived
    from had h join public.take_on_standing(p_kind, (select array_agg(former_id) from had)) s on s.id = h.former_id
   order by h.key, s.archived, h.taken_back_at desc, h.id;
$function$
