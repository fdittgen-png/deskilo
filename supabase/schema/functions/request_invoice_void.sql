-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_invoice_void(p_invoice_id uuid, p_reason text DEFAULT ''::text, p_goods jsonb DEFAULT NULL::jsonb, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
begin
  if p_request_id is not null then
    return public.request_invoice_void_v1(p_invoice_id, p_request_id, p_reason, p_goods);
  end if;
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null then raise exception 'unknown invoice' using errcode = 'DKB02'; end if;
  perform public.my_active_member(v_inv.workspace_id);
  perform public.request_not_waiting(v_inv.workspace_id, 'invoice_void', v_inv.member_id,
    jsonb_build_object('invoice_id', p_invoice_id, 'reason', left(coalesce(p_reason, ''), 300)));
  return public.invoice_void_asked(p_invoice_id, p_reason, p_goods);
end
$function$
