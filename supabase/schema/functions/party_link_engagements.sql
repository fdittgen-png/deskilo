-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.party_link_engagements(l party_links)
 RETURNS TABLE(engagement_id uuid, valid_from date, valid_until date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select e.id, e.valid_from, e.valid_until
    from public.session_practitioner_engagements e
    join public.session_practitioner_engagement_suppliers es on es.engagement_id = e.id
    join public.party_links s on s.workspace_id = e.workspace_id and s.subject_kind = 'supplier' and s.supplier_id = es.supplier_id
                             and s.target_workspace_id = l.target_workspace_id and s.state = 'confirmed'
   where e.workspace_id = l.workspace_id and e.practitioner_id = l.practitioner_id
     and not public.dated_beside_real(l.workspace_id, l.target_workspace_id)
$function$
