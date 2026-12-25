-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_withheld(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_filter_by text, p_filter_value text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with others as (
    select s.session_ids
      from public.session_sale_scope(p_workspace_id, p_from, p_to, 'practitioner', nullif(p_filter_by, 'practitioner'),
                                     case when p_filter_by <> 'practitioner' then p_filter_value end) s
     where 'others' = any (s.keys)
  )
  select (exists (select 1 from others) and (
            select count(distinct b.member_id) from public.session_bookings b
             where b.workspace_id = p_workspace_id and b.session_id in (select unnest(o.session_ids) from others o)
               and b.state in ('booked', 'attended', 'no_show')) < (public.kpi_registry() #>> '{sessions.value,min_cohort}')::int)
      or (p_filter_by is not distinct from 'practitioner'
          and public.session_kpi_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value))
$function$
