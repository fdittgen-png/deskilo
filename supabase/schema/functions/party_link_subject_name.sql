-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.party_link_subject_name(l party_links)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    case l.subject_kind
      when 'teacher' then (select p.display_name from public.session_practitioners p where p.id = l.practitioner_id)
      when 'supplier' then (select s.name from public.suppliers s where s.id = l.supplier_id)
    end, '')
$function$
