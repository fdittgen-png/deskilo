-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_addresses_erase(p_workspace_id uuid, p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  delete from public.customer_addresses where workspace_id = p_workspace_id and member_id = p_member;
  perform public.request_answers_erase(p_workspace_id, array['customer_address_save', 'customer_address_archive'], p_member);
end;
$function$
