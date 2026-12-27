-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.former_member_party_make(p_member members)
 RETURNS billing_parties
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_party public.billing_parties;
  v_known jsonb;
begin
  select * into v_party from public.billing_parties b where b.member_id = p_member.id for update;
  if v_party.member_id is not null then
    if v_party.archived_at is not null then
      update public.billing_parties set archived_at = null, revision = revision + 1
       where member_id = p_member.id returning * into v_party;
    end if;
    return v_party;
  end if;
  v_known := public.former_member_known(p_member);
  if coalesce(v_known ->> 'first_name', v_known ->> 'last_name', v_known ->> 'company', '') = '' then return null; end if;
  insert into public.billing_parties (member_id, workspace_id, courtesy, first_name, last_name, company, street, postal_code,
                                      city, subdivision, country_code, vat_id, legal_id, email, phone)
  select p_member.id, p_member.workspace_id, coalesce(v_known ->> 'courtesy', ''), coalesce(v_known ->> 'first_name', ''),
         coalesce(v_known ->> 'last_name', ''), coalesce(v_known ->> 'company', ''), coalesce(v_known ->> 'street', ''),
         coalesce(v_known ->> 'postal_code', ''), coalesce(v_known ->> 'city', ''), coalesce(v_known ->> 'subdivision', ''),
         upper(coalesce(v_known ->> 'country_code', '')), coalesce(v_known ->> 'vat_id', ''), coalesce(v_known ->> 'legal_id', ''),
         coalesce(v_known ->> 'email', ''), coalesce(v_known ->> 'phone', '')
  returning * into v_party;
  return v_party;
end
$function$
