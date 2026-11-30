-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.link_service_fulfilment_invoice_v1(p_workspace_id uuid, p_fulfilment_id uuid, p_invoice_id uuid, p_line_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_f public.service_fulfilments;
  v_inv public.invoices;
  v_link public.service_fulfilment_invoice_links;
begin
  v_actor := public.service_fulfilment_actor(p_workspace_id);
  -- the invoice first, then the engagement: the order `open_service_fulfilment_v1` takes
  perform 1 from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id for no key update;
  select * into v_f from public.service_fulfilments f
   where f.id = p_fulfilment_id and f.workspace_id = p_workspace_id for update;
  if v_f.id is null then raise exception 'unknown engagement' using errcode = 'DKF01', detail = 'fulfilment'; end if;
  if v_f.source_kind <> 'direct' then
    raise exception 'only a direct engagement is linked to an invoice line' using errcode = 'DKF03', detail = 'not_direct';
  end if;
  select * into v_inv from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id;
  if v_inv.id is null then raise exception 'unknown invoice' using errcode = 'DKF01', detail = 'invoice'; end if;
  if v_inv.member_id <> v_f.subject_member_id or v_inv.total_cents <= 0 then
    raise exception 'the invoice is not made out to this engagement''s customer' using errcode = 'DKF03', detail = 'subject';
  end if;
  if not exists (select 1 from jsonb_array_elements(v_inv.lines) l
                  where l #>> '{commercial,line_id}' = p_line_id::text) then
    raise exception 'unknown line of the invoice' using errcode = 'DKF01', detail = 'line';
  end if;
  select * into v_link from public.service_fulfilment_invoice_links k
   where k.workspace_id = p_workspace_id and k.invoice_id = p_invoice_id and k.line_id = p_line_id;
  if v_link.id is not null then
    if v_link.fulfilment_id <> v_f.id then
      raise exception 'that line answers for another engagement' using errcode = 'DKF03', detail = 'taken';
    end if;
  else
    -- a line that came from a quote already has its engagement through the quote
    if exists (select 1 from public.customer_quote_conversions c where c.invoice_id = p_invoice_id) then
      raise exception 'that line answers for its quote''s engagement' using errcode = 'DKF03', detail = 'taken';
    end if;
    -- nor one that already has its own engagement as an invoice line
    if exists (select 1 from public.service_fulfilments o
                where o.workspace_id = p_workspace_id and o.source_kind = 'invoice'
                  and o.source_id = p_invoice_id and o.source_line_id = p_line_id) then
      raise exception 'that line already has its own engagement' using errcode = 'DKF03', detail = 'taken';
    end if;
    insert into public.service_fulfilment_invoice_links
      (workspace_id, fulfilment_id, invoice_id, line_id, linked_by_member_id)
    values (p_workspace_id, v_f.id, p_invoice_id, p_line_id, v_actor.id);
  end if;
  return jsonb_build_object('fulfilment', public.service_fulfilment_json(v_f));
end
$function$
