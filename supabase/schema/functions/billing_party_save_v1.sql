-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_party_save_v1(p_workspace uuid, p_subject uuid, p_party jsonb, p_expected_revision integer DEFAULT NULL::integer, p_capacity text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_current public.billing_parties;
  v_party jsonb;
  v_new public.billing_parties;
begin
  perform public.billing_manage_guard(p_workspace);
  if p_capacity is not null and p_capacity not in ('business', 'consumer') then
    raise exception 'unknown customer capacity' using errcode = '22023';
  end if;
  if p_capacity is not null and not public.has_permission(p_workspace, 'issueInvoices') then
    raise exception 'setting the customer capacity needs the right to issue invoices' using errcode = 'DKN01';
  end if;
  -- Only a billing customer: the billing data of a regular member stays with the
  -- existing flows. Anything else answers exactly as an unknown id does, so the
  -- refusal never says that a member exists.
  select * into v_member from public.members m
   where m.id = p_subject and m.workspace_id = p_workspace and public.customer_record_kept(m)
   for update;
  if v_member.id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  v_party := public.billing_party_clean(p_party);
  select * into v_current from public.billing_parties where member_id = p_subject for update;
  if v_current.member_id is null then
    if p_expected_revision is not null and p_expected_revision <> 0 then
      raise exception 'the billing identity changed since it was read' using errcode = 'DKU05';
    end if;
    insert into public.billing_parties (member_id, workspace_id, courtesy, first_name, last_name, company,
                                        street, postal_code, city, subdivision, country_code, vat_id,
                                        legal_id, email, phone)
    select p_subject, p_workspace, coalesce(v_party ->> 'courtesy', ''), coalesce(v_party ->> 'first_name', ''),
           coalesce(v_party ->> 'last_name', ''), coalesce(v_party ->> 'company', ''),
           coalesce(v_party ->> 'street', ''), coalesce(v_party ->> 'postal_code', ''),
           coalesce(v_party ->> 'city', ''), coalesce(v_party ->> 'subdivision', ''),
           upper(coalesce(v_party ->> 'country_code', '')), coalesce(v_party ->> 'vat_id', ''),
           coalesce(v_party ->> 'legal_id', ''), coalesce(v_party ->> 'email', ''),
           coalesce(v_party ->> 'phone', '')
    returning * into v_new;
  else
    if p_expected_revision is not null and p_expected_revision <> v_current.revision then
      raise exception 'the billing identity changed since it was read' using errcode = 'DKU05';
    end if;
    update public.billing_parties b set
      courtesy = coalesce(v_party ->> 'courtesy', b.courtesy),
      first_name = coalesce(v_party ->> 'first_name', b.first_name),
      last_name = coalesce(v_party ->> 'last_name', b.last_name),
      company = coalesce(v_party ->> 'company', b.company),
      street = coalesce(v_party ->> 'street', b.street),
      postal_code = coalesce(v_party ->> 'postal_code', b.postal_code),
      city = coalesce(v_party ->> 'city', b.city),
      subdivision = coalesce(v_party ->> 'subdivision', b.subdivision),
      country_code = upper(coalesce(v_party ->> 'country_code', b.country_code)),
      vat_id = coalesce(v_party ->> 'vat_id', b.vat_id),
      legal_id = coalesce(v_party ->> 'legal_id', b.legal_id),
      email = coalesce(v_party ->> 'email', b.email),
      phone = coalesce(v_party ->> 'phone', b.phone),
      revision = b.revision + 1
     where b.member_id = p_subject
    returning * into v_new;
  end if;
  if p_capacity is not null then
    update public.members set customer_capacity = p_capacity where id = p_subject;
  end if;
  return public.billing_party_json(v_new);
end
$function$
