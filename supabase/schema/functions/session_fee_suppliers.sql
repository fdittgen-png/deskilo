-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_suppliers(p_session_id uuid, p_practitioner_id uuid, p_engagement_id uuid)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when e.kind in ('contractor', 'supplied')
              then array(select l.supplier_id from public.session_practitioner_engagement_suppliers l where l.engagement_id = e.id)
              when s.state <> 'cancelled' and coalesce(e.kind, 'unstated') = 'unstated'
              then array(select distinct os.supplier_id from public.session_practitioner_engagements o
                           join public.session_practitioner_engagement_suppliers os on os.engagement_id = o.id
                          where o.workspace_id = s.workspace_id and o.practitioner_id = p_practitioner_id)
              else '{}' end
    from public.sessions s
    left join public.session_practitioner_engagements e on e.workspace_id = s.workspace_id and e.id = p_engagement_id
   where s.id = p_session_id;
$function$
