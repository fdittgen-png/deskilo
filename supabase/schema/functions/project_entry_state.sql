-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_entry_state(w uuid, only_project uuid DEFAULT NULL::uuid)
 RETURNS TABLE(entry uuid, state text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
 -- the lines of the drafts are read once for all entries, not once for each: 'in', not a join, which a planner without figures runs line by line
 with work as materialized (
  select x.id,x.billable,x.review,x.invoice_line,d.id draft,d.status from public.project_entries x
   left join public.standalone_invoice_drafts d on d.workspace_id=w and d.id=x.invoice
   where x.workspace_id=w and x.kind in ('Time','Sale') and (only_project is null or x.project=only_project)
 )
 select x.id,case when x.review is not null then x.review when x.draft is not null and (x.invoice_line is null or (x.draft,x.invoice_line::text) in (
   -- compared as text: a caller's own line id need not be a uuid
   select d.id,lower(l->>'line_id') from public.standalone_invoice_drafts d cross join lateral jsonb_array_elements(d.lines) l
    where d.workspace_id=w and d.id in (select draft from work where invoice_line is not null))) then case x.status when 'issued' then 'invoiced' else 'in_review' end
   when x.billable then 'ready' else 'not_billable' end from work x
$function$
