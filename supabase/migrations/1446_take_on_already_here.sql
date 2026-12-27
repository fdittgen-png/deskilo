-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new table no app reads, new functions, and new keys beside alike and record_id in the remarks of a line; an app of the last release
--  names a customer or a supplier as before and has its own words for a reason it does not know)
--
-- A file that is taken over marks the lines of people and companies who are here already, by the rules of the forms (1435).
--   * same_person_hits is the comparison. same_person_v1 asks it for a form, take_on_remark for each line of a file.
--   * Whoever may bring a kind of file reads its lines, whoever brought it. So a line itself holds only what all of them read: the
--     customers for a file of customers, the suppliers for one of suppliers. What the person who had the file checked reads beyond that
--     stands in take_on_row_remarks and is answered to that person alone, as long as they read the record.
--   * take_on_lines_v1 answers the lines with their remarks and the name of each record as it is now: no name is kept with a remark.
--   * A remark joins, takes and refuses nothing.
-- And two things for whoever has a joined record: their own page learns which records are theirs (my_joined_records_v1), and a letter
-- about an invoice of before goes to the address of the record that stays.

-- ── 1. the comparison, for forms and files ──────────────────────────────────────────────────────────────────────────

create function public.same_person_reads(p_workspace uuid, p_list text default null)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'people', p_list is null, 'detail', p_list is null,
    'customers', p_list is distinct from 'suppliers' and public.billing_customers_readable(p_workspace),
    'contacts', p_list is null and public.billing_customers_readable(p_workspace) and public.feature_effective(p_workspace, 'salesOrders'),
    'personal', p_list is null and public.has_permission(p_workspace, 'viewPersonalData'),
    'members', p_list is null and public.has_permission(p_workspace, 'manageMembers'),
    'services', p_list is null and public.has_permission(p_workspace, 'manageServices'),
    'suppliers', p_list is distinct from 'customers'
      and p_workspace in (select public.workspaces_permitting(array['viewFinances', 'manageBilling', 'managePurchases'])),
    'supplier_contacts', p_list is null and p_workspace in (select public.workspaces_permitting(array['viewFinances', 'manageBilling'])));
$fn$;
revoke execute on function public.same_person_reads(uuid, text) from public, anon, authenticated;
comment on function public.same_person_reads(uuid, text) is
  'Which records of people and companies the caller reads; with a list named (customers, suppliers), of that list alone. people: members, accounts and teachers are asked. detail: a hit says since when and with how many invoices.';

create function public.same_person_hits(p_workspace uuid, p_facts jsonb, p_kind text default null, p_id uuid default null,
                                        p_reads jsonb default null, p_except uuid[] default '{}')
returns jsonb language plpgsql stable security definer set search_path = public
-- no table is read whole for a question, whatever its statistics say
set enable_seqscan = off as $fn$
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
            select a.id from public.members a
             where v_people and a.workspace_id::text = v_space and public.person_compared_keys(a.managed_name, '', '', '', '', '', '', '', '') && v_names
            union
            select b.member_id from public.billing_parties b
             where v_people and b.workspace_id::text = v_space and public.person_compared_keys(b.first_name, b.last_name, b.company, b.vat_id, b.legal_id, b.email, b.phone, b.postal_code, b.country_code) && v_names) s
      join public.members m on m.id = s.id
  ), people as (
    select m.id, m as member, b as party, x.company,
           array(select distinct k from found f, unnest(f.keys) k
                  where f.member_id = m.id and k = any (v_given) and f.reads = 'all') as keys
      from (select distinct f.member_id from found f where f.reads is not null) d
      join public.members m on m.id = d.member_id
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
$fn$;
revoke execute on function public.same_person_hits(uuid, jsonb, text, uuid, jsonb, uuid[]) from public, anon, authenticated;
comment on function public.same_person_hits(uuid, jsonb, text, uuid, jsonb, uuid[]) is
  'Who is, or could be, the person or company of the given facts, among the records the caller reads: p_reads is what same_person_reads said, asked here when it is not given. p_except names the records left out. It asks for no right to make a record: its callers do.';

-- restates 1435
create or replace function public.same_person_v1(p_workspace uuid, p_facts jsonb, p_kind text default null, p_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.same_person_guard(p_workspace);
  return public.same_person_hits(p_workspace, p_facts, p_kind, p_id);
end;
$fn$;
revoke execute on function public.same_person_v1(uuid, jsonb, text, uuid) from public, anon;

-- A gin index keeps new entries in a list of their own that every question walks through until the table is vacuumed. A file of
-- 10,000 customers leaves them all there. Written into the index at once, a check right after loading takes a little more than half
-- the time, and saving a customer takes as long as before.
do $$
declare
  v_index text;
begin
  foreach v_index in array array['billing_parties_compared_idx', 'managed_identities_compared_idx', 'profiles_compared_idx',
    'suppliers_compared_idx', 'session_practitioners_compared_idx', 'customer_contacts_compared_idx',
    'supplier_contacts_compared_idx', 'profiles_shown_name_idx', 'members_shown_name_idx'] loop
    execute format('alter index public.%I set (fastupdate = off)', v_index);
    perform gin_clean_pending_list(format('public.%I', v_index)::regclass);
  end loop;
end $$;

-- ── 2. what one reader alone is told ────────────────────────────────────────────────────────────────────────────────

create table public.take_on_row_remarks (
  row_id uuid primary key references public.take_on_rows(id) on delete cascade,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  reader_id uuid not null references auth.users(id) on delete cascade,
  remarks jsonb not null check (jsonb_typeof(remarks) = 'array')
);
select public.ensure_system_columns('take_on_row_remarks');
select public.ensure_table_guards('public.take_on_row_remarks',
  array['manageBillingCustomers', 'manageBilling', 'managePurchases'], null);
create index take_on_row_remarks_workspace on public.take_on_row_remarks (workspace_id);
create index take_on_row_remarks_reader on public.take_on_row_remarks (reader_id);
-- no client reads or writes it directly: take_on_lines_v1 answers it to its reader
revoke all on public.take_on_row_remarks from public, anon, authenticated;
comment on table public.take_on_row_remarks is
  'The remarks of a line for the person who had the file checked, where they read more records than everybody who may bring such a file.';
comment on column public.take_on_row_remarks.reader_id is 'The account the remarks are answered to; nobody else learns that there are any.';
comment on column public.take_on_row_remarks.remarks is 'All remarks for that reader, in the form of take_on_rows.remarks: ids and reasons, no name.';
comment on column public.take_on_rows.remarks is
  'The records the line resembles, among those everybody reads who may bring such a file: record_id, kind, strength, relation, and alike, the fact that agrees. Nothing is joined by it. Null once the values are emptied.';

-- Emptying, erasing or refilling a line resets its remarks; the ones of its reader go with them.
create function public.take_on_row_remarks_follow()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  delete from public.take_on_row_remarks where row_id = new.id;
  return null;
end;
$fn$;
revoke execute on function public.take_on_row_remarks_follow() from public, anon, authenticated;
comment on function public.take_on_row_remarks_follow() is 'Removes what one reader was told about a line when the remarks of the line are reset.';
create trigger take_on_row_remarks_follow after update of remarks on public.take_on_rows
  for each row when (new.remarks is null or new.remarks = '[]'::jsonb) execute function public.take_on_row_remarks_follow();

-- ── 3. the remarks of a file ────────────────────────────────────────────────────────────────────────────────────────

create function public.take_on_person_facts(p_kind text, p_data jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select case p_kind
    when 'customers' then jsonb_build_object('first_name', p_data ->> 'first_name', 'last_name', p_data ->> 'last_name',
      'company', p_data ->> 'company', 'vat_id', p_data ->> 'vat_id', 'legal_id', p_data ->> 'legal_id', 'email', p_data ->> 'email',
      'phone', p_data ->> 'phone', 'postal_code', p_data ->> 'postal_code', 'country_code', p_data ->> 'country_code')
    -- the contact of a supplier is a free text: an address or a number in it is read as the form reads it
    when 'suppliers' then jsonb_build_object('name', p_data ->> 'name', 'vat_id', p_data ->> 'vat_id',
      'email', case when p_data ->> 'contact' like '%@%' then p_data ->> 'contact' end,
      'phone', case when p_data ->> 'contact' not like '%@%' and p_data ->> 'contact' ~ '[0-9]' then p_data ->> 'contact' end,
      'postal_code', p_data ->> 'postal_code', 'country_code', p_data ->> 'country_code') end;
$fn$;
revoke execute on function public.take_on_person_facts(text, jsonb) from public, anon, authenticated;
comment on function public.take_on_person_facts(text, jsonb) is 'The facts of a line by which a person or company is compared, as a form sends them.';

create function public.take_on_remarks_of(p_hits jsonb, p_alike jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  with said as (
    select h ->> 'id' as id, n,
           jsonb_build_object('alike', case h ->> 'reason' when 'name_postal_code' then 'name' else h ->> 'reason' end, 'record_id', h ->> 'id',
                              'kind', h ->> 'kind', 'strength', h ->> 'strength', 'relation', h ->> 'relation') as remark
      from jsonb_array_elements(p_hits) with ordinality x(h, n)
    union all
    select a ->> 'record_id', 1000 + n, a from jsonb_array_elements(p_alike) with ordinality y(a, n)
     where not exists (select 1 from jsonb_array_elements(p_hits) z(h) where h ->> 'id' = a ->> 'record_id')
  )
  select coalesce(jsonb_agg(remark order by n), '[]'::jsonb) from (select * from said order by n limit public.same_person_hit_limit()) s;
$fn$;
revoke execute on function public.take_on_remarks_of(jsonb, jsonb) from public, anon, authenticated;
comment on function public.take_on_remarks_of(jsonb, jsonb) is
  'The remarks of a line: the hits of the comparison, the surest first, then the records that are only written alike.';

create function public.take_on_written_alike(p_workspace uuid, p_kind text, p_rows uuid[], p_except uuid[])
returns table(id uuid, remarks jsonb) language sql stable security definer set search_path = public as $fn$
  with entered as (
    select r.id, n.alike, n.value
      from public.take_on_rows r
      cross join lateral (values
        ('name', public.take_on_alike(r.data ->> case when p_kind = 'customers' then 'company' else 'name' end)),
        ('name', public.take_on_alike(concat(r.data ->> 'first_name', r.data ->> 'last_name'))),
        ('email', lower(btrim(r.data ->> case when p_kind = 'customers' then 'email' else 'contact' end)))) n(alike, value)
     where r.id = any (p_rows)
  ), held as (
    select p.member_id record_id, n.alike, n.value,
           case when m.status = 'customer' then 'customer' when m.status = 'exited' then 'former_member'
                when m.origin = 'guest' and m.user_id is null then 'client' else 'member' end as kind
      from public.billing_parties p join public.members m on m.id = p.member_id
      cross join lateral (values ('name', public.take_on_alike(p.company)),
                                 ('name', public.take_on_alike(concat(p.first_name, p.last_name))),
                                 ('email', lower(btrim(p.email)))) n(alike, value)
     where p_kind = 'customers' and p.workspace_id = p_workspace and p.member_id <> all (p_except) and public.member_is_somebody(m)
    union all
    select s.id, n.alike, n.value, 'supplier'
      from public.suppliers s
      cross join lateral (values ('name', public.take_on_alike(s.name)), ('email', lower(btrim(s.contact)))) n(alike, value)
     where p_kind = 'suppliers' and s.workspace_id = p_workspace and s.id <> all (p_except)
  ), found as (
    select f.*, row_number() over (partition by f.id order by f.alike, f.record_id) n
      -- a record that has both the name and the address of the line is said once, by the address
      from (select distinct on (e.id, h.record_id) e.id, h.alike, h.record_id, h.kind
              from entered e join held h on h.alike = e.alike and h.value = e.value
             where e.value <> '' and (e.alike = 'name' or e.value like '%@%')
             order by e.id, h.record_id, h.alike) f
  )
  select f.id, jsonb_agg(jsonb_build_object('alike', f.alike, 'record_id', f.record_id, 'kind', f.kind,
                           'strength', case f.alike when 'email' then 'probably' else 'name_only' end, 'relation', 'same') order by f.n)
    from found f where f.n <= public.same_person_hit_limit() group by f.id;
$fn$;
revoke execute on function public.take_on_written_alike(uuid, text, uuid[], uuid[]) from public, anon, authenticated;
comment on function public.take_on_written_alike(uuid, text, uuid[], uuid[]) is
  'The customers or suppliers whose name is written like the one of a line but for spaces and signs, whichever field it stands in, or who have its e-mail address: what the comparison of the forms leaves out and a file always said.';

create or replace function public.take_on_remark(p_workspace uuid, p_kind text, p_rows uuid[])
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_except uuid[];
  -- the rights are the same for every line: they are asked once
  v_reads jsonb := public.same_person_reads(p_workspace) || '{"detail": false}';
  v_list jsonb;
  r record;
  v_own jsonb;
  v_all jsonb;
begin
  if p_kind not in ('customers', 'suppliers') then return; end if;
  v_list := public.same_person_reads(p_workspace, p_kind);
  v_except := array(select public.take_on_withdrawn(p_workspace, 'customers') union all select public.take_on_withdrawn(p_workspace, 'suppliers'));
  for r in
    select t.id, public.take_on_person_facts(p_kind, t.data) as facts, coalesce(a.remarks, '[]'::jsonb) as alike
      from public.take_on_rows t left join public.take_on_written_alike(p_workspace, p_kind, p_rows, v_except) a on a.id = t.id
     where t.id = any (p_rows) and t.data is not null
  loop
    v_own := public.same_person_hits(p_workspace, r.facts, p_reads => v_reads, p_except => v_except) -> 'hits';
    -- whoever brings such a file reads its list, so without a hit of their own there is none for everybody either
    v_all := case when v_own = '[]'::jsonb then v_own
                  else public.same_person_hits(p_workspace, r.facts, p_reads => v_list, p_except => v_except) -> 'hits' end;
    v_own := public.take_on_remarks_of(v_own, r.alike);
    v_all := public.take_on_remarks_of(v_all, r.alike);
    continue when v_own = '[]'::jsonb;
    if v_all <> '[]'::jsonb then update public.take_on_rows set remarks = v_all where id = r.id; end if;
    if v_own <> v_all then
      insert into public.take_on_row_remarks (row_id, workspace_id, reader_id, remarks) values (r.id, p_workspace, auth.uid(), v_own)
      on conflict (row_id) do update set reader_id = excluded.reader_id, remarks = excluded.remarks;
    end if;
  end loop;
end;
$fn$;
revoke execute on function public.take_on_remark(uuid, text, uuid[]) from public, anon, authenticated;

-- ── 4. reading the lines ────────────────────────────────────────────────────────────────────────────────────────────

create function public.person_record_named(p_workspace uuid, p_kind text, p_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select case when not coalesce(public.person_record_readable(p_workspace,
                case when p_kind in ('customer', 'client', 'former_member') then 'member' else p_kind end, p_id), false) then null
    when p_kind = 'teacher' then (select jsonb_build_object('name', t.display_name) from public.session_practitioners t where t.id = p_id)
    when p_kind = 'supplier' then (select jsonb_build_object('name', s.name) from public.suppliers s where s.id = p_id)
    when p_kind = 'supplier_contact' then (
      select jsonb_build_object('name', c.name, 'of', jsonb_build_object('kind', 'supplier', 'id', s.id, 'name', s.name))
        from public.supplier_contacts c join public.suppliers s on s.id = c.supplier_id where c.id = p_id)
    when p_kind = 'customer_contact' then (
      select jsonb_build_object('name', c.name, 'of', jsonb_build_object('kind', 'customer', 'id', c.member_id,
               'name', public.person_record_named(p_workspace, 'customer', c.member_id) ->> 'name'))
        from public.customer_contacts c where c.id = p_id)
    else (select jsonb_build_object('name', coalesce(
                   case when m.status = 'customer' then nullif(btrim(b.company), '') end, nullif(public.session_person_name(m), ''), ''))
            from public.members m left join public.billing_parties b on b.member_id = m.id where m.id = p_id) end;
$fn$;
revoke execute on function public.person_record_named(uuid, text, uuid) from public, anon, authenticated;
comment on function public.person_record_named(uuid, text, uuid) is
  'What a record of a person or company is called now, and for a contact whose it is. Null for a record the caller does not read.';

create function public.take_on_row_marks(p_row public.take_on_rows)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce((select jsonb_agg(e order by n)
                     from public.take_on_row_remarks x, jsonb_array_elements(x.remarks) with ordinality y(e, n)
                    where x.row_id = p_row.id and x.reader_id = auth.uid()
                      and public.person_record_named(x.workspace_id, e ->> 'kind', (e ->> 'record_id')::uuid) is not null),
                  p_row.remarks, '[]'::jsonb);
$fn$;
revoke execute on function public.take_on_row_marks(public.take_on_rows) from public, anon, authenticated;
comment on function public.take_on_row_marks(public.take_on_rows) is
  'The remarks of a line for the caller: their own where they had the file checked and still read the records, else those for everybody who may bring such a file.';

create function public.take_on_marked_lines(p_batch uuid)
returns setof integer language sql stable security definer set search_path = public as $fn$
  select r.line from public.take_on_rows r
   where r.batch_id = p_batch
     and (r.remarks <> '[]'::jsonb or (exists (select 1 from public.take_on_row_remarks x where x.row_id = r.id and x.reader_id = auth.uid())
                                       and public.take_on_row_marks(r) <> '[]'::jsonb));
$fn$;
revoke execute on function public.take_on_marked_lines(uuid) from public, anon, authenticated;
comment on function public.take_on_marked_lines(uuid) is 'The lines of a file that have a remark for the caller.';

create function public.take_on_batch_read(p_workspace uuid, p_batch uuid)
returns public.take_on_batches language plpgsql stable security definer set search_path = public as $fn$
declare
  b public.take_on_batches;
begin
  perform public.take_on_any_guard(p_workspace);
  select * into b from public.take_on_batches where id = p_batch and workspace_id = p_workspace;
  if b.id is null or not public.take_on_may(p_workspace, b.kind) then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "unknown"}'::jsonb, 'this file is not known here');
  end if;
  return b;
end;
$fn$;
revoke execute on function public.take_on_batch_read(uuid, uuid) from public, anon, authenticated;
comment on function public.take_on_batch_read(uuid, uuid) is
  'A file for whoever may bring such a file; for whoever brings files of another kind it is unknown, as one that does not exist.';

create function public.take_on_lines_v1(p_workspace uuid, p_batch uuid, p_filter text default 'all', p_after integer default 0,
                                        p_limit integer default 100)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  b public.take_on_batches := public.take_on_batch_read(p_workspace, p_batch);
  v_limit integer := least(greatest(coalesce(p_limit, 100), 1), 1000);
  v_answer jsonb;
begin
  if p_filter is null or p_filter not in ('all', 'remarked', 'accepted', 'refused', 'known') then
    perform public.refuse('DKG11', '{"field": "filter", "reason": "unknown"}'::jsonb, 'the lines are all of them, those with a remark or those of one verdict');
  end if;
  with page as (
    select r as line_row, r.line, row_number() over (order by r.line) n
      from public.take_on_rows r
     where r.batch_id = b.id and r.line > coalesce(p_after, 0)
       and case p_filter when 'all' then true when 'remarked' then r.line in (select public.take_on_marked_lines(b.id)) else r.verdict = p_filter end
     order by r.line limit v_limit + 1
  )
  select jsonb_build_object('more', count(*) > v_limit, 'lines', coalesce(jsonb_agg(jsonb_build_object(
           'line', p.line, 'key', (p.line_row).key, 'data', (p.line_row).data, 'verdict', (p.line_row).verdict, 'refusal', (p.line_row).refusal,
           'record_id', (p.line_row).record_id, 'applied_at', (p.line_row).applied_at,
           -- a remark of before 1446 says neither what the record is nor how sure it is
           'remarks', (select coalesce(jsonb_agg(d.known || e || coalesce(public.person_record_named(b.workspace_id,
                                coalesce(e ->> 'kind', d.known ->> 'kind'), (e ->> 'record_id')::uuid), '{}'::jsonb) order by o), '[]'::jsonb)
                         from jsonb_array_elements(public.take_on_row_marks(p.line_row)) with ordinality m(e, o)
                         cross join lateral (select jsonb_build_object('relation', 'same', 'kind', rtrim(b.kind, 's'),
                           'strength', case e ->> 'alike' when 'email' then 'probably' else 'name_only' end) as known) d))
           order by p.line) filter (where p.n <= v_limit), '[]'::jsonb))
    into v_answer from page p;
  return v_answer;
end;
$fn$;
revoke execute on function public.take_on_lines_v1(uuid, uuid, text, integer, integer) from public, anon;
grant execute on function public.take_on_lines_v1(uuid, uuid, text, integer, integer) to authenticated;
comment on function public.take_on_lines_v1(uuid, uuid, text, integer, integer) is
  'The lines of a file after a given one, each with what became of it and the records it resembles that the caller reads, by their names of now.';

create function public.take_on_remarked_v1(p_workspace uuid, p_batch uuid)
returns integer language plpgsql stable security definer set search_path = public as $fn$
declare
  b public.take_on_batches := public.take_on_batch_read(p_workspace, p_batch);
begin
  return (select count(*) from public.take_on_marked_lines(b.id));
end;
$fn$;
revoke execute on function public.take_on_remarked_v1(uuid, uuid) from public, anon;
grant execute on function public.take_on_remarked_v1(uuid, uuid) to authenticated;
comment on function public.take_on_remarked_v1(uuid, uuid) is 'How many lines of a file have a remark for the caller.';

-- ── 5. a call of the check ──────────────────────────────────────────────────────────────────────────────────────────

-- The comparison takes longer than the check of the values alone: a call looks at 100 lines and the app asks again while
-- lines are left.
do $$
declare
  v_def text := pg_get_functiondef('public.take_on_check_v1(uuid,uuid)'::regprocedure);
  v_old constant text := 'verdict is null order by line limit 200)';
begin
  if (length(v_def) - length(replace(v_def, v_old, ''))) <> length(v_old) then
    raise exception 'anchor not found once in take_on_check_v1' using errcode = 'XX000';
  end if;
  execute replace(v_def, v_old, 'verdict is null order by line limit 100)');
end $$;

-- ── 6. the records that were joined into one's own ──────────────────────────────────────────────────────────────────

-- A member reads the invoices of a customer record that was joined into theirs, but not its row in members.
create function public.my_joined_records_v1(p_workspace uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('record_id', j.id, 'joined_into', j.joined_into) order by j.id), '[]'::jsonb)
    from public.members me
    cross join lateral unnest(public.member_records(me.id)) r(id)
    join public.members j on j.id = r.id and j.joined_into is not null
   where me.workspace_id = p_workspace and me.user_id = auth.uid() and j.id <> me.id;
$fn$;
revoke execute on function public.my_joined_records_v1(uuid) from public, anon;
grant execute on function public.my_joined_records_v1(uuid) to authenticated;
comment on function public.my_joined_records_v1(uuid) is
  'The records of a business that were joined into the caller''s own membership, each with the record it was joined into. An empty list for anybody else.';

-- ── 7. where a letter about an invoice goes ─────────────────────────────────────────────────────────────────────────

-- The address of a person or company is kept on the record that stays. An invoice of a joined record keeps the record it was written
-- for, so its reminder and its e-mail ask the one that stays first, and its own record only where that one has no address.
-- restates 1423
create or replace function public.invoice_customer_address(p_invoice_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with typed as (
    select a.email
      from public.invoices i
      left join lateral (
        select e.email
          from (values (1, public.member_record_kept(i.member_id)), (2, i.member_id)) r(n, id)
          join public.members m on m.id = r.id
          left join public.billing_parties b on b.member_id = m.id and b.workspace_id = i.workspace_id
          left join public.profiles p on p.id = m.user_id
          left join public.managed_identities mi on mi.member_id = m.id and mi.workspace_id = i.workspace_id
          cross join lateral (select coalesce(nullif(btrim(b.email), ''),
                    case when m.user_id is not null then nullif(btrim(p.email), '')
                         else nullif(btrim(mi.identity ->> 'email'), '') end) as email) e
         where e.email is not null
         order by r.n limit 1) a on true
     where i.id = p_invoice_id
  ), judged as (
    select t.email, t.email ~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$'
                    and t.email !~ '[\r\n]' as fits
      from typed t
  )
  select jsonb_build_object('address', case when j.fits then j.email end,
                            'problem', case when not j.fits then j.email end)
    from judged j
$fn$;
revoke execute on function public.invoice_customer_address(uuid) from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1446);
