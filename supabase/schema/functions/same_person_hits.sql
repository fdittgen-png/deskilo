-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.same_person_hits(p_workspace uuid, p_facts jsonb, p_kind text DEFAULT NULL::text, p_id uuid DEFAULT NULL::uuid, p_reads jsonb DEFAULT NULL::jsonb, p_except uuid[] DEFAULT '{}'::uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
 SET enable_seqscan TO 'off'
AS $function$
declare
  -- Asked as text so that no index of the workspace answers it: right after a file was loaded a table has no statistics, and the
  -- planner would read every record of the business and compare each instead of asking the index of the compared keys.
  v_space constant text := p_workspace::text;
  v_reads jsonb := coalesce(p_reads, public.same_person_reads(p_workspace));
  v_people boolean := (v_reads -> 'people')::boolean;
  v_detail boolean := (v_reads -> 'detail')::boolean;
  v_facts jsonb := case when jsonb_typeof(p_facts) = 'object' then p_facts else '{}'::jsonb end;
  v_name text := btrim(coalesce(v_facts ->> 'name', ''));
  v_company boolean := coalesce(v_facts ->> 'party' = 'company',
                                btrim(coalesce(v_facts ->> 'company', '')) <> '');
  v_country text;
  v_zone text;
  v_given text[];
  v_wide text[];
  v_names text[];
  v_open uuid;
  v_phone text;
  v_customers boolean;
  v_contacts boolean;
  v_personal boolean;
  v_members boolean;
  v_services boolean;
  v_suppliers boolean;
  v_supplier_contacts boolean;
  v_hits jsonb;
begin
  select w.country_code, w.timezone into v_country, v_zone from public.workspaces w where w.id = p_workspace;
  v_given := public.person_compared_keys(
    coalesce(nullif(v_name, ''), v_facts ->> 'first_name'), case when v_name = '' then v_facts ->> 'last_name' end,
    coalesce(nullif(btrim(v_facts ->> 'company'), ''), v_name), v_facts ->> 'vat_id', v_facts ->> 'legal_id',
    v_facts ->> 'email', v_facts ->> 'phone', v_facts ->> 'postal_code',
    coalesce(nullif(btrim(v_facts ->> 'country_code'), ''), v_country));
  if cardinality(v_given) = 0 then return jsonb_build_object('hits', '[]'::jsonb, 'more', false); end if;

  -- A record without a country is indexed by the digits it was written with. It is looked for in those forms too, and then
  -- compared again with the country of the business (or of the customer, for a contact).
  v_phone := public.phone_compared(v_facts ->> 'phone', coalesce(nullif(btrim(v_facts ->> 'country_code'), ''), v_country));
  v_wide := v_given || array_remove(array[
    'p|' || regexp_replace(coalesce(v_facts ->> 'phone', ''), '[^0-9]', '', 'g'), 'p|' || substr(v_phone, 2)], null)
    || array(select 'p|' || z || substr(v_phone, 2 + length(c.code))
               from (select distinct split_part(value, ':', 1) as code from jsonb_each_text(public.country_calling_codes())) c, unnest(array['', '0', '06', '8']) z
              where starts_with(v_phone, '+' || c.code))
    || array(select 'v|' || substr(k, 5) from unnest(v_given) k where k like 'v|%');

  -- the record a form has open, when the caller reads it: any other one changes nothing
  if public.person_record_readable(p_workspace, case when p_kind in ('customer', 'client', 'former_member') then 'member' else p_kind end, p_id)
  then v_open := p_id; end if;
  v_names := array(select k from unnest(v_given) k where k like 'n|%');

  v_customers := (v_reads -> 'customers')::boolean;
  v_contacts := (v_reads -> 'contacts')::boolean;
  v_personal := (v_reads -> 'personal')::boolean;
  v_members := (v_reads -> 'members')::boolean;
  v_services := (v_reads -> 'services')::boolean;
  v_suppliers := (v_reads -> 'suppliers')::boolean;
  v_supplier_contacts := (v_reads -> 'supplier_contacts')::boolean;

  with found as materialized (
    -- what each source knows of a person; [reads] is null where the caller does not read it, and then it counts for nothing
    select b.member_id, public.person_compared_keys(b.first_name, b.last_name, b.company, b.vat_id, b.legal_id, b.email, b.phone, b.postal_code, coalesce(nullif(btrim(b.country_code), ''), v_country)) as keys, 'all' as reads
      from public.billing_parties b
     where v_customers and b.workspace_id::text = v_space and public.person_compared_keys(b.first_name, b.last_name, b.company, b.vat_id, b.legal_id, b.email, b.phone, b.postal_code, b.country_code) && v_wide
    union all
    select i.member_id, public.person_compared_keys(i.identity ->> 'first_name', i.identity ->> 'last_name', i.identity ->> 'company', i.identity ->> 'vat_id', i.identity ->> 'legal_id', i.identity ->> 'email', i.identity ->> 'phone', i.identity ->> 'postal_code', coalesce(nullif(btrim(i.identity ->> 'country_code'), ''), v_country)),
           case when (m.status <> 'customer' or v_customers) and public.can_manage_managed_profile(m.id) then 'all' end
      from public.managed_identities i join public.members m on m.id = i.member_id
     where v_people and i.workspace_id::text = v_space and public.person_compared_keys(i.identity ->> 'first_name', i.identity ->> 'last_name', i.identity ->> 'company', i.identity ->> 'vat_id', i.identity ->> 'legal_id', i.identity ->> 'email', i.identity ->> 'phone', i.identity ->> 'postal_code', i.identity ->> 'country_code') && v_wide
    union all
    select m.id, public.person_compared_keys(case when btrim(coalesce(p.first_name, '') || coalesce(p.last_name, '')) = '' then p.display_name else p.first_name end, p.last_name, p.company, p.vat_id, p.legal_id, p.email, p.phone, p.postal_code, coalesce(nullif(btrim(p.country_code), ''), v_country)),
           case when 'operational' = any (public.member_profile_purposes(p_workspace, p.id)) then 'all' end
      -- the accounts are searched by themselves first (offset 0): else each member of the business is compared
      from (select p.* from public.profiles p
             where public.person_compared_keys(case when btrim(coalesce(p.first_name, '') || coalesce(p.last_name, '')) = '' then p.display_name else p.first_name end, p.last_name, p.company, p.vat_id, p.legal_id, p.email, p.phone, p.postal_code, p.country_code) && v_wide offset 0) p
      join public.members m on m.user_id = p.id and m.workspace_id::text = v_space
     where v_people
    union all
    -- the address of the account, for whoever member_emails answers
    select m.id, array['e|' || lower(u.email)], 'all'
      from auth.users u join public.members m on m.user_id = u.id and m.workspace_id::text = v_space
     where v_personal and m.status <> 'pending' and u.is_sso_user = false
       and u.email = lower(btrim(coalesce(v_facts ->> 'email', '')))
    union all
    -- The name the lists show, for whoever reads that name: found by each of the places it can come from, then compared as it is
    -- shown. A company or another name of the same person is no part of it.
    select m.id, public.person_compared_keys(public.session_person_name(m), '', '', '', '', '', '', '', ''),
           case when public.member_name_readable(m)
                  or 'operational' = any (public.member_profile_purposes(p_workspace, m.user_id)) then 'all' end
      from (select a.id from (select p.id from public.profiles p where public.person_compared_keys(p.display_name, '', '', '', '', '', '', '', '') && v_names offset 0) p
              join public.members a on a.user_id = p.id and a.workspace_id::text = v_space
             where v_people
            union
            select a.id from (select a.id from public.members a where v_people and a.workspace_id::text = v_space and public.person_compared_keys(a.managed_name, '', '', '', '', '', '', '', '') && v_names offset 0) a
            union
            select b.member_id from (select b.member_id from public.billing_parties b where v_people and b.workspace_id::text = v_space and public.person_compared_keys(b.first_name, b.last_name, b.company, b.vat_id, b.legal_id, b.email, b.phone, b.postal_code, b.country_code) && v_names offset 0) b) s
      join public.members m on m.id = s.id
  ), people as (
    select m.id, m as member, b as party, x.company,
           array(select distinct k from found f, unnest(f.keys) k
                  where f.member_id = m.id and k = any (v_given) and f.reads = 'all') as keys
      from (select distinct f.member_id from found f where f.reads is not null) d
      join public.members m on m.id = d.member_id and m.id = any (array(select f.member_id from found f))
      left join public.billing_parties b on b.member_id = m.id and v_customers
      left join public.managed_identities i on i.member_id = m.id
      -- a member is a person whose invoices may name a company; a customer with a company name is that company
      cross join lateral (select case when m.status = 'customer' then coalesce(btrim(b.company), '') <> ''
        else v_people and public.can_manage_managed_profile(m.id) and btrim(coalesce(i.identity ->> 'company', '')) <> ''
             and btrim(coalesce(i.identity ->> 'first_name', '') || coalesce(i.identity ->> 'last_name', '')) = '' end as company) x
     where public.member_is_somebody(m)
  ), hits as (
    select 'member' as base, p.id, p.keys, p.company,
           case when (p.member).status = 'customer' and v_customers then 'customer'
                when (p.member).status = 'exited' then 'former_member'
                when (p.member).status = 'customer' or ((p.member).origin = 'guest' and (p.member).user_id is null) then 'client'
                else 'member' end as kind,
           coalesce(case when (p.member).status = 'customer' then nullif(btrim((p.party).company), '') end,
                    nullif(public.session_person_name(p.member), ''), '') as name,
           case when v_detail then jsonb_build_object(
             'since', (case when (p.member).status = 'customer' and v_customers then (p.party).created_datetime
                            when (p.member).status <> 'customer' then (p.member).joined_at::timestamptz end at time zone v_zone)::date,
             'until', case when (p.member).status = 'exited' and (v_members or (p.party).member_id is not null)
                           then public.member_left_on(p.id) end,
             'archived', coalesce((p.member).status = 'customer' and (p.party).archived_at is not null, false),
             'one_time', v_customers and (p.member).one_time,
             'invoices', case when public.may_view_member_finances(p.id)
                              then (select count(*) from public.invoices i where i.member_id = any (public.member_records(p.id)) and i.workspace_id = p_workspace) end,
             'roles', to_jsonb(array_remove(array[
               case when (p.member).status <> 'customer' and (p.party).member_id is not null and (p.party).archived_at is null
                    then 'customer' end,
               case when v_services and exists (select 1 from public.session_practitioners t
                                                 where t.workspace_id = p_workspace and t.member_id = p.id and t.retired_at is null)
                    then 'teacher' end,
               case when v_suppliers and exists (select 1 from public.suppliers s
                                                  where s.workspace_id = p_workspace and s.person_id = (p.member).person_id)
                    then 'supplier' end], null))) else '{}'::jsonb end as more
      from people p
    union all
    select 'teacher', t.id, public.person_compared_keys(t.display_name, '', '', '', '', '', '', '', ''), false, 'teacher', t.display_name,
           jsonb_build_object('archived', t.retired_at is not null)
      from public.session_practitioners t
     where v_people and t.workspace_id::text = v_space and public.person_compared_keys(t.display_name, '', '', '', '', '', '', '', '') && v_wide
       and (v_services or t.id in (select x.practitioner_id from public.session_teachers_v1(p_workspace) x))
       -- a teacher who is a member is answered once, as the member with that role
       and not (v_services and t.member_id is not null and t.retired_at is null
                and exists (select 1 from people p where p.id = t.member_id and cardinality(p.keys) > 0))
    union all
    -- a supplier has one name, of a person or of a company: it is taken for what the question is about
    select 'supplier', s.id, public.person_compared_keys(s.name, '', s.name, s.tax_id_entered, '', '', '', s.postal_code, coalesce(nullif(btrim(s.country_code), ''), v_country)), v_company, 'supplier', s.name,
           jsonb_build_object('since', (s.created_datetime at time zone v_zone)::date, 'archived', s.status <> 'active')
      from public.suppliers s
     where v_suppliers and s.workspace_id::text = v_space and public.person_compared_keys(s.name, '', s.name, s.tax_id_entered, '', '', '', s.postal_code, s.country_code) && v_wide
    union all
    select 'customer_contact', c.id, public.person_compared_keys(c.name, '', '', '', '', c.email, c.phone, '', coalesce(nullif(btrim(b.country_code), ''), v_country)), false, 'customer_contact', c.name,
           jsonb_build_object('archived', c.retired_at is not null, 'of', jsonb_build_object('kind', 'customer', 'id', m.id,
             'name', coalesce(nullif(btrim(b.company), ''), public.session_person_name(m))))
      from public.customer_contacts c join public.members m on m.id = c.member_id
      left join public.billing_parties b on b.member_id = m.id
     where v_contacts and c.workspace_id::text = v_space and public.person_compared_keys(c.name, '', '', '', '', c.email, c.phone, '', '') && v_wide and public.member_is_somebody(m)
    union all
    select 'supplier_contact', c.id, public.person_compared_keys(c.name, '', '', '', '', c.email, c.phone, '', coalesce(nullif(btrim(s.country_code), ''), v_country)), false, 'supplier_contact', c.name,
           jsonb_build_object('archived', c.retired_at is not null,
                              'of', jsonb_build_object('kind', 'supplier', 'id', s.id, 'name', s.name))
      from public.supplier_contacts c join public.suppliers s on s.id = c.supplier_id
     where v_supplier_contacts and c.workspace_id::text = v_space and public.person_compared_keys(c.name, '', '', '', '', c.email, c.phone, '', '') && v_wide
  ), judged as (
    select h.*, r.places
      from hits h
      cross join lateral (
        select array_agg(distinct array_position(array['v', 'r', 'e', 'p', 'z', 'n'], translate(left(k, 1), 'c', 'n'))) as places
          from unnest(h.keys) k
         where k = any (v_given)
           -- two companies are not the same for the name of a person in both, nor two people for their employer's
           and not (v_company and h.company and h.base <> 'supplier' and k ~ '^z?n[|]')
           and not (not v_company and not h.company and k ~ '^z?c[|]' and h.base <> 'supplier')) r
     where r.places is not null
       and h.id is distinct from v_open and h.id <> all (p_except)
       and not exists (select 1 from public.people_told_apart a
                        where a.workspace_id = p_workspace and v_open is not null and a.one_id = least(h.id, v_open) and a.other_id = greatest(h.id, v_open))
  ), ranked as (
    select j.*, (select min(x) from unnest(j.places) x) as best,
           row_number() over (order by (select min(x) from unnest(j.places) x), lower(j.name), j.id) as place
      from judged j
  )
  select jsonb_build_object(
           'hits', coalesce(jsonb_agg(jsonb_build_object(
             'kind', r.kind, 'id', r.id, 'name', r.name,
             'relation', case when r.company = v_company then 'same' when r.company then 'works_for' else 'contact_of' end,
             'strength', case when r.best <= 3 then 'probably' when r.best <= 5 then 'could_be' else 'name_only' end,
             'reason', (array['vat_id', 'legal_id', 'email', 'phone', 'name_postal_code', 'name'])[r.best],
             'reasons', (select jsonb_agg((array['vat_id', 'legal_id', 'email', 'phone', 'name_postal_code', 'name'])[x] order by x)
                           from unnest(r.places) x)) || r.more order by r.place)
             filter (where r.place <= public.same_person_hit_limit()), '[]'::jsonb),
           'more', coalesce(max(r.place), 0) > public.same_person_hit_limit())
    into v_hits from ranked r;
  return v_hits;
end;
$function$
