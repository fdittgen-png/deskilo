-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_document_language(p_workspace_id uuid, p_member_id uuid, p_country text, p_subdivision text, p_on date)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_facts jsonb := public.document_language_facts(p_country, p_on);
  v_required text;
  v_customer text;
  v_locale text;
begin
  v_required := v_facts #>> array['required_by_subdivision',
    upper(regexp_replace(btrim(coalesce(p_subdivision, '')), '^[A-Za-z]{2}-', ''))];
  if public.document_language_supported(v_required) then
    return v_required;
  end if;
  if coalesce((v_facts ->> 'customer_language')::boolean, false) and p_member_id is not null then
    select coalesce(m.preferred_locale_override, p.preferred_locale)
      into v_customer
      from public.members m left join public.profiles p on p.id = m.user_id and not public.member_profile_closed(m.id)
     where m.id = p_member_id and m.workspace_id = p_workspace_id;
    if public.document_language_supported(v_customer) then
      return v_customer;
    end if;
  end if;
  select w.default_locale into v_locale from public.workspaces w where w.id = p_workspace_id;
  return public.business_document_language(v_locale, p_country, p_on);
end;
$function$
