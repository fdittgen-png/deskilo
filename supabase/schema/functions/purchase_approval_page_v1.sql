-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_approval_page_v1(p_workspace_id uuid, p_after_created timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 100)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid := public.purchase_approval_actor(p_workspace_id);
  v_limit int := least(greatest(coalesce(p_limit, 100), 1), 200);
  v_rows jsonb; v_total bigint; v_version text; v_n int; v_created timestamptz; v_id uuid;
begin
  if (p_after_created is null) <> (p_after_id is null) then
    raise exception using errcode = '22023', message = 'both cursor fields are required';
  end if;
  with eligible as materialized (
    select * from public.purchase_approval_eligible(p_workspace_id, v_member) limit 100001
  ), page as (
    select e.*, row_number() over (order by e.created_datetime desc, e.id desc) as rn
      from eligible e
     where p_after_created is null or (e.created_datetime, e.id) < (p_after_created, p_after_id)
     order by e.created_datetime desc, e.id desc limit v_limit + 1
  )
  select (select count(*) from eligible),
         (select md5(coalesce(string_agg(id::text || ':' || revision::text || ':' ||
                   extract(epoch from created_datetime)::text || ':' || gross_cents::text || ':' ||
                   can_approve::text || ':' || can_reject::text, ',' order by id), '')) from eligible),
         coalesce(jsonb_agg(jsonb_build_object(
           'id', d.id, 'kind', d.kind, 'state', d.state, 'category', d.category,
           'original_reference', d.original_reference, 'currency', d.currency,
           'received_on', d.received_on, 'supplier_id', d.supplier_id,
           'purchase_lines', jsonb_build_array(jsonb_build_object('gross_cents', p.gross_cents))
         ) order by p.rn) filter (where p.rn <= v_limit), '[]'::jsonb),
         count(*)::int,
         (array_agg(p.created_datetime order by p.rn) filter (where p.rn = v_limit))[1],
         (array_agg(p.id order by p.rn) filter (where p.rn = v_limit))[1]
    into v_total, v_version, v_rows, v_n, v_created, v_id
    from page p join public.purchase_documents d on d.id = p.id and d.workspace_id = p_workspace_id;
  if v_total > 100000 then
    raise exception using errcode = '54000', message = 'purchase approval queue exceeds read limit';
  end if;
  return jsonb_build_object('count', v_total, 'version', v_version, 'rows', v_rows,
    'next', case when v_n > v_limit then jsonb_build_object('created', v_created, 'id', v_id) end);
end;
$function$
