-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_vat_check(p_member_id uuid, p_vat_id text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('vat_id', c.vies_vat_id, 'status', c.vies_status, 'consultation', coalesce(c.vies_consultation, ''),
                            'checked_at', c.vies_checked_at)
    from (select 0 i, m.vies_vat_id, m.vies_status, m.vies_consultation, m.vies_checked_at from public.members m where m.id = p_member_id
          union all
          select 1, n.vies_vat_id, n.vies_status, n.vies_consultation, n.vies_checked_at from public.customer_vat_numbers n
           where n.member_id = p_member_id) c
   where c.vies_status is not null and btrim(coalesce(p_vat_id, '')) <> ''
     and public.vies_vat_parts(c.vies_vat_id, '') = public.vies_vat_parts(p_vat_id, '')
   -- a number that was the first one can be a further one now: the newest answer about it holds, whichever row it stands on
   order by c.vies_checked_at desc nulls last, c.i limit 1;
$function$
