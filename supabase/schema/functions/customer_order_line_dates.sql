-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_line_dates(o customer_orders, r customer_order_revisions)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with ship as (
    select s.line_id, s.ship_confirmed_on from public.customer_order_ship_dates s
     where s.order_id = o.id and s.workspace_id = o.workspace_id
  ), head as (
    select (select h.ship_confirmed_on from ship h where h.line_id = '') as day
  ), lines as (
    select e ->> 'line_id' as line_id,
           coalesce(r.requested_on, public.document_day(e ->> 'requested_on')) as wanted,
           case when r.requested_on is not null then 'order'
                when public.document_day(e ->> 'requested_on') is not null then 'line' else 'none' end as wanted_source,
           coalesce(h.day, (select s.ship_confirmed_on from ship s where s.line_id = e ->> 'line_id')) as ships,
           case when h.day is not null then 'order'
                when exists (select 1 from ship s where s.line_id = e ->> 'line_id') then 'line' else 'none' end as ship_source
      from jsonb_array_elements(case when jsonb_typeof(r.lines) = 'array' then r.lines else '[]'::jsonb end) e
     cross join head h
     where jsonb_typeof(e) = 'object' and e ->> 'line_id' is not null
  )
  select coalesce(jsonb_object_agg(l.line_id, jsonb_build_object(
           'requested_on', l.wanted, 'requested_source', l.wanted_source,
           'ship_confirmed_on', l.ships, 'ship_source', l.ship_source,
           'late_vs_requested', coalesce(l.ships > l.wanted, false))), '{}'::jsonb)
    from lines l;
$function$
