-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_standing(p_kind text, p_ids uuid[])
 RETURNS TABLE(id uuid, archived boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.member_id, p.archived_at is not null
    from public.billing_parties p join public.members m on m.id = p.member_id
   where p_kind = 'customers' and p.member_id = any (p_ids) and m.status <> 'exited'
  union all
  select s.id, s.status = 'archived' from public.suppliers s where p_kind = 'suppliers' and s.id = any (p_ids)
  union all
  select i.id, not i.active from public.services i where p_kind = 'items' and i.id = any (p_ids)
  union all
  select m.id, false from public.stock_movements m where p_kind = 'stock' and m.id = any (p_ids);
$function$
