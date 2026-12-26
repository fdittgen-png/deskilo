-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_tax_exemption_certificate(p_workspace_id uuid, p_member_id uuid, p_kind text, p_state text, p_number text, p_valid_from date, p_valid_to date, p_file_path text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'not allowed';
  end if;
  perform public.require_feature(p_workspace_id, 'salesTax');
  if not exists (select 1 from public.members m
                  where m.id = p_member_id and m.workspace_id = p_workspace_id) then
    raise exception 'unknown member';
  end if;
  insert into public.tax_exemption_certificates
    (workspace_id, member_id, kind, state, number, valid_from, valid_to, file_path)
  values (p_workspace_id, p_member_id, p_kind, upper(btrim(p_state)), btrim(p_number),
          coalesce(p_valid_from, public.workspace_today(p_workspace_id)), p_valid_to, coalesce(p_file_path, ''))
  returning id into v_id;
  return v_id;
end;
$function$
