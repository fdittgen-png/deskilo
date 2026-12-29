-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.draft_goods_again_v1(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_actor public.members;
  v_old public.invoices;
  v_id uuid;
begin
  v_actor := public.issuing_member(p_workspace_id);
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_old from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id and i.voided_at is not null for update;
  if v_old.id is null or not exists (select 1 from public.invoice_goods_out_lines(p_workspace_id, p_invoice_id)) then
    raise exception 'no goods of this invoice are with the customer' using errcode = 'DKI04', detail = '{"reason": "goods_not_out"}';
  end if;
  select d.id into v_id from public.standalone_invoice_drafts d
   where d.workspace_id = p_workspace_id and d.goods_of_invoice_id = p_invoice_id and d.status = 'draft' limit 1;
  if v_id is not null then return v_id; end if;
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, buyer_reference, purchase_order,
                                                lines, goods_of_invoice_id)
  select p_workspace_id, d.subject_member_id, public.workspace_today(p_workspace_id),
         public.workspace_today(p_workspace_id) + greatest(d.due_on - d.service_date, 0), d.buyer_reference, d.purchase_order,
         (select jsonb_agg((case when o.quantity = (e ->> 'quantity')::numeric then e else e - 'units' end)
                           || jsonb_build_object('quantity', trim_scale(o.quantity)::text) order by n)
            from jsonb_array_elements(d.lines) with ordinality x (e, n)
            join public.invoice_goods_out_lines(p_workspace_id, p_invoice_id) o on o.line_id = e ->> 'line_id'), p_invoice_id
    from public.standalone_invoice_drafts d where d.workspace_id = p_workspace_id and d.issued_invoice_id = p_invoice_id
  returning id into v_id;
  return v_id;
end;
$function$
