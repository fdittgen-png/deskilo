-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_line_origins(o customer_orders, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with lines as (
    select e ->> 'line_id' as line_id, nullif(e -> 'origin', 'null'::jsonb) as origin
      from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
     where jsonb_typeof(e) = 'object' and e ->> 'line_id' is not null
  ), accepted as (
    select r.quote_id, r.revision, r.lines
      from public.customer_quote_decisions d
      join public.customer_quote_revisions r on r.id = d.revision_id
     where d.quote_id = o.origin_quote_id and d.decision = 'accepted' and jsonb_typeof(r.lines) = 'array'
  ), named as (
    select l.line_id, (l.origin ->> 'id')::uuid as quote_id, (l.origin ->> 'revision')::integer as revision,
           l.origin ->> 'line_id' as quote_line_id, false as inferred
      from lines l
     where l.origin ->> 'kind' = 'quote'
    union all
    select l.line_id, a.quote_id, a.revision, l.line_id, true
      from lines l cross join accepted a
     where l.origin is null
       and exists (select 1 from jsonb_array_elements(a.lines) q where q ->> 'line_id' = l.line_id)
  )
  select coalesce(jsonb_object_agg(n.line_id, jsonb_build_object(
           'kind', 'quote', 'id', n.quote_id, 'revision', n.revision, 'line_id', n.quote_line_id,
           'inferred', n.inferred, 'quote_reference', q.reference,
           'quote_line_no', public.document_line_numbers(qr.lines) ->> n.quote_line_id)), '{}'::jsonb)
    from named n
    left join public.customer_quotes q on q.id = n.quote_id and q.workspace_id = o.workspace_id
    left join public.customer_quote_revisions qr
      on qr.quote_id = n.quote_id and qr.revision = n.revision and qr.workspace_id = o.workspace_id;
$function$
