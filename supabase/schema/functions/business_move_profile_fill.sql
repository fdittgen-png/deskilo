-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_profile_fill(p_who uuid, p_members uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb; v_name text; v_country text;
begin
  select coalesce(mi.identity, '{}'), m.managed_name into v, v_name
    from public.members m join public.workspaces w on w.id = m.workspace_id left join public.managed_identities mi on mi.member_id = m.id
   where m.id = any (p_members) and m.user_id is null
   order by (mi.member_id is not null) desc, (w.environment = 'prod') desc, m.id limit 1;
  if not found then return; end if;
  v_country := upper(btrim(coalesce(v ->> 'country_code', '')));
  if not public.country_known(v_country, 'postal') then v_country := ''; end if;
  update public.profiles p set
    display_name = coalesce(nullif(p.display_name, ''), v_name, ''),
    courtesy     = coalesce(nullif(p.courtesy, ''), v ->> 'courtesy', p.courtesy),
    first_name   = coalesce(nullif(p.first_name, ''), v ->> 'first_name', ''), last_name = coalesce(nullif(p.last_name, ''), v ->> 'last_name', ''),
    company      = coalesce(nullif(p.company, ''), v ->> 'company', '')
   where p.id = p_who;
  update public.profiles p set
    street = coalesce(v ->> 'street', ''), postal_code = coalesce(v ->> 'postal_code', ''), city = coalesce(v ->> 'city', ''),
    country_code = coalesce(nullif(p.country_code, ''), v_country), subdivision = coalesce(nullif(p.subdivision, ''), public.subdivision_code(v ->> 'subdivision'))
   where p.id = p_who and concat(p.street, p.postal_code, p.city, p.address) = '' and coalesce(p.country_code, '') in ('', v_country);
end
$function$
