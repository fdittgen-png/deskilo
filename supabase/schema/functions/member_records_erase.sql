-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_records_erase(p_workspace uuid, p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  foreach v_id in array public.member_records(p_member) loop
    delete from public.member_notes where from_member_id = v_id;
    delete from public.business_move_before where member_id = v_id;
    update public.business_move_undone set reason = '', user_id = null where member_id = v_id;
    delete from public.workspace_whatsapp_group_marks where member_id = v_id;
    perform public.customer_addresses_erase(p_workspace, v_id);
    perform public.customer_vat_numbers_erase(p_workspace, v_id);
    perform public.take_on_values_erase(p_workspace, v_id);
    perform public.member_absences_erase(p_workspace, v_id);
    perform public.client_records_erase(p_workspace, v_id);
    perform public.employee_bank_erase(p_workspace, v_id);
    if v_id <> p_member then
      update public.billing_parties set first_name = '', last_name = '-', company = '', street = '', postal_code = '', city = '', email = '',
             phone = '', vat_id = '', legal_id = '', archived_at = coalesce(archived_at, now()), revision = revision + 1
       where member_id = v_id;
      -- a billing customer holds no managed profile, and is not to be written there
      update public.members set managed_identity = '{}'::jsonb, managed_name = ''
       where id = v_id and status <> 'customer' and (managed_identity <> '{}'::jsonb or managed_name <> '');
      -- the kept profile itself, of which the row above holds a short copy
      delete from public.managed_identities where member_id = v_id;
      perform public.billing_access_end_all(v_id, 'the membership was erased');
    end if;
  end loop;
end;
$function$
