-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_member_vat_treatment(p_member_id uuid, p_treatment text, p_reason text DEFAULT ''::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_target public.members;
begin
  select * into v_target from public.members where id = p_member_id;
  if v_target.id is null then raise exception 'unknown member'; end if;
  if not public.has_permission(v_target.workspace_id, 'issueInvoices') then
    raise exception 'not allowed to set the VAT treatment';
  end if;
  if p_treatment is distinct from 'auto' then
    perform public.require_feature(v_target.workspace_id, 'vatCounterparty');
  end if;
  if p_treatment not in ('auto', 'domestic', 'reverse_charge', 'export', 'exempt') then
    raise exception 'unknown VAT treatment';
  end if;
  update public.members
     set vat_treatment = p_treatment,
         vat_exemption_reason = left(coalesce(p_reason, ''), 200)
   where id = p_member_id;
end;
$function$
