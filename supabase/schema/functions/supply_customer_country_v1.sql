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
  v_user uuid;
begin
  perform public.issuing_member(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  if public.country_known(v_code, 'postal') is not true then
    raise exception 'an unknown country' using errcode = 'DKQ24', detail = 'country';
  end if;
  if p_address_id is not null then
    update public.customer_addresses set country_code = v_code, revision = revision + 1
     where id = p_address_id and workspace_id = p_workspace_id and member_id = p_subject and country_code = '';
  elsif public.standalone_invoice_buyer(p_workspace_id, p_subject) ? 'country_missing' then
    select m.user_id into v_user from public.members m where m.id = p_subject;
    if public.billing_party_buyer(p_workspace_id, p_subject) is not null then
      update public.billing_parties set country_code = v_code where member_id = p_subject and workspace_id = p_workspace_id;
    elsif exists (select 1 from public.profiles p where p.id = v_user) then
      update public.profiles set country_code = v_code where id = v_user;
    else
      update public.managed_identities set identity = identity || jsonb_build_object('country_code', v_code) where member_id = p_subject;
    end if;
  end if;
  return public.goods_abroad_facts(p_workspace_id, p_subject);
end
$function$
