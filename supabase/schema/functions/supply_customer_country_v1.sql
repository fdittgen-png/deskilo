-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supply_customer_country_v1(p_workspace_id uuid, p_subject uuid, p_country text, p_address_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_code text := public.eu_country_code(p_country);
  v_owner text := case when p_address_id is not null then 'billing' else public.customer_record_owner(p_workspace_id, p_subject) end;
  v_missing boolean := public.standalone_invoice_buyer(p_workspace_id, p_subject) ? 'country_missing';
begin
  perform public.issuing_member(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  if v_owner = 'billing' then
    perform public.billing_manage_guard(p_workspace_id);
  elsif v_owner = 'identity' and not public.customer_record_may(p_workspace_id, p_subject, v_owner) then
    raise exception 'not allowed to manage this profile' using errcode = 'DKN01';
  end if;
  if public.country_known(v_code, 'postal') is not true then
    raise exception 'an unknown country' using errcode = 'DKQ24', detail = 'country';
  end if;
  if p_address_id is not null then
    update public.customer_addresses set country_code = v_code, revision = revision + 1
     where id = p_address_id and workspace_id = p_workspace_id and member_id = p_subject and country_code = '';
  elsif v_missing and v_owner = 'billing' then
    update public.billing_parties set country_code = v_code, revision = revision + 1
     where member_id = p_subject and workspace_id = p_workspace_id;
  elsif v_missing and v_owner = 'identity' then
    update public.managed_identities set identity = identity || jsonb_build_object('country_code', v_code)
     where member_id = p_subject and workspace_id = p_workspace_id;
    update public.members m set managed_identity = public.managed_identity_public(i.identity)
      from public.managed_identities i where m.id = p_subject and i.member_id = m.id;
  elsif v_missing then
    raise exception 'this person keeps their own details' using errcode = 'DKQ24', detail = 'own_profile';
  end if;
  return public.goods_abroad_facts(p_workspace_id, p_subject);
end
$function$
