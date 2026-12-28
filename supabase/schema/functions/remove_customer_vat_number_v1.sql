-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remove_customer_vat_number_v1(p_workspace_id uuid, p_subject uuid, p_number_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.customer_vat_may(p_workspace_id, p_subject) is not true then
    raise exception 'writing the VAT numbers of a customer needs its own right' using errcode = 'DKN01';
  end if;
  delete from public.customer_vat_numbers n where n.id = p_number_id and n.workspace_id = p_workspace_id and n.member_id = p_subject;
  return public.customer_vat_numbers_v1(p_workspace_id, p_subject);
end
$function$
