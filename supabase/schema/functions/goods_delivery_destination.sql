-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_destination(p_workspace_id uuid, p_source_kind text, p_source_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_order uuid := case when p_source_kind = 'order' then p_source_id end;
  v_quote uuid := case when p_source_kind = 'quote' then p_source_id end;
  v_header jsonb;
  v_lines jsonb;
  v_places integer;
  v_ids text;
  v_to jsonb;
begin
  if p_source_kind = 'invoice' then
    select i.order_id into v_order from public.customer_order_invoicings i
     where i.workspace_id = p_workspace_id and i.invoice_id = p_source_id;
    select c.quote_id into v_quote from public.customer_quote_conversions c
     where c.workspace_id = p_workspace_id and c.invoice_id = p_source_id;
  end if;
  if v_order is not null then
    select r.header, r.lines into v_header, v_lines from public.customer_order_revisions r
     where r.order_id = v_order and r.status = 'confirmed' and r.superseded_at is null;
  elsif v_quote is not null then
    select r.header, r.lines into v_header, v_lines from public.customer_quote_decisions d
      join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = v_quote;
  end if;
  select count(distinct public.document_address_place(x.address)), string_agg(x.line_id, ',' order by x.line_id),
         (array_agg(x.address order by x.line_id))[1]
    into v_places, v_ids, v_to
    from (select e ->> 'line_id' as line_id, public.document_line_destination(v_header, e) as address
            from jsonb_array_elements(coalesce(v_lines, '[]'::jsonb)) e
           where e ->> 'line_id' in (select lower(s ->> 'line_id') from jsonb_array_elements(p_lines) s)) x;
  if v_places > 1 then
    raise exception 'one delivery goes to one address' using errcode = 'DKJ07', detail = v_ids;
  end if;
  return jsonb_strip_nulls(jsonb_build_object('delivery_mode', v_header ->> 'delivery_mode', 'ship_to', v_to));
end;
$function$
