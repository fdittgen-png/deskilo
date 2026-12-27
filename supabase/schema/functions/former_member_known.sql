-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.former_member_known(p_member members)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.managed_identity_clean(case
    when p_member.user_id is null then
      (select mi.identity from public.managed_identities mi where mi.member_id = p_member.id)
    else
      (select jsonb_build_object('courtesy', p.courtesy, 'first_name', p.first_name, 'last_name',
                case when btrim(p.first_name || p.last_name) = '' then p.display_name else p.last_name end)
              || case when p_member.status <> 'exited'
                        or public.member_left_on(p_member.id) >= public.workspace_today(p_member.workspace_id)
                   then jsonb_build_object('company', p.company, 'street', coalesce(nullif(p.street, ''), p.address), 'postal_code', p.postal_code,
                          'city', p.city, 'subdivision', p.subdivision, 'country_code', p.country_code, 'vat_id', p.vat_id,
                          'legal_id', p.legal_id, 'email', p.email, 'phone', p.phone)
                   else coalesce((select jsonb_build_object('company', i.parties #>> '{buyer,company}', 'street', i.parties #>> '{buyer,street}',
                                           'postal_code', i.parties #>> '{buyer,postal_code}', 'city', i.parties #>> '{buyer,city}',
                                           'country_code', i.parties #>> '{buyer,country}', 'vat_id', i.parties #>> '{buyer,vat_id}',
                                           'legal_id', i.parties #>> '{buyer,legal_id}', 'email', i.parties #>> '{buyer,email}',
                                           'phone', i.parties #>> '{buyer,phone}')
                                    from public.invoices i
                                   where i.workspace_id = p_member.workspace_id and i.member_id = p_member.id and i.voided_at is null
                                   order by i.issued_at desc, i.id desc limit 1), '{}'::jsonb) end
         from public.profiles p where p.id = p_member.user_id) end)
$function$
