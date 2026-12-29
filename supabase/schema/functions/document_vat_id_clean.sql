-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_vat_id_clean(p_workspace_id uuid, p_subject uuid, p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_chosen text;
begin
  if nullif(p_header -> 'buyer_vat_id', 'null'::jsonb) is null then return p_header; end if;
  select n.vat_id into v_chosen from public.customer_vat_numbers_of(p_workspace_id, p_subject) n
   where jsonb_typeof(p_header -> 'buyer_vat_id') = 'string'
     and public.vies_vat_parts(n.vat_id, n.country) = public.vies_vat_parts(p_header ->> 'buyer_vat_id', n.country) limit 1;
  if v_chosen is null then
    raise exception 'a document names a VAT number its customer has' using errcode = 'DKQ06', detail = 'buyer_vat_id';
  end if;
  return p_header || jsonb_build_object('buyer_vat_id', v_chosen);
end
$function$
