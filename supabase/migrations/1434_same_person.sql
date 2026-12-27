-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Before a second record of the same person or company is made, the server says which one is here.
--
--   * same_person_v1 compares what a form holds with the customers, members, people who left, clients at the desk, teachers,
--     suppliers and contacts of the business, and answers with the record, the reason and how strong it is. It writes nothing.
--   * It answers with what the caller reads anyway, kind by kind. A record they do not read changes nothing in the answer.
--   * people_tell_apart_v1 remembers "It is somebody else" for two records.
--
-- How a form writes the pair: while the question stands, the new record does not exist, so the form keeps the hits that were
-- answered with "It is somebody else". Once its record is saved, it calls people_tell_apart_v1 with the id it got, those hits
-- and a request id of its own, which it sends again after a failure. A form that never comes to it has lost nothing: the
-- question is asked once more. A form that opens a record that exists names it to same_person_v1, which then leaves out the
-- record itself and everybody it was told apart from.
--
-- An app of the last release calls none of this and goes on as before.

-- ── 1. what is compared ──────────────────────────────────────────────────────────────────────────────────────────────

-- The calling code of each country, by its two letters, and after a colon what its national form begins with where that is not
-- a zero that is left out abroad: "-" for a zero that stays. A country that is missing has its numbers compared by their digits.
create or replace function public.country_calling_codes()
returns jsonb language sql immutable set search_path = public as $fn$
  select '{
    "AD":"376","AE":"971","AL":"355","AM":"374","AR":"54","AT":"43","AU":"61","AZ":"994","BA":"387","BD":"880","BE":"32","BF":"226",
    "BG":"359","BH":"973","BJ":"229","BR":"55","BY":"375:8","CA":"1","CD":"243","CG":"242","CH":"41","CI":"225","CL":"56","CM":"237",
    "CN":"86","CO":"57","CR":"506","CU":"53","CY":"357","CZ":"420","DE":"49","DK":"45","DZ":"213","EC":"593","EE":"372","EG":"20",
    "ES":"34","ET":"251","FI":"358","FO":"298","FR":"33","GA":"241","GB":"44","GE":"995","GF":"594","GG":"44","GH":"233","GI":"350",
    "GP":"590","GR":"30","HK":"852","HR":"385","HT":"509","HU":"36:06","ID":"62","IE":"353","IL":"972","IM":"44","IN":"91","IQ":"964",
    "IR":"98","IS":"354","IT":"39:-","JE":"44","JO":"962","JP":"81","KE":"254","KH":"855","KR":"82","KW":"965","KZ":"7:8","LB":"961",
    "LI":"423","LK":"94","LT":"370","LU":"352","LV":"371","LY":"218","MA":"212","MC":"377","MD":"373","ME":"382","MG":"261","MK":"389",
    "ML":"223","MQ":"596","MR":"222","MT":"356","MU":"230","MX":"52","MY":"60","NC":"687","NE":"227","NG":"234","NL":"31","NO":"47",
    "NP":"977","NZ":"64","OM":"968","PA":"507","PE":"51","PF":"689","PH":"63","PK":"92","PL":"48","PM":"508","PR":"1","PS":"970",
    "PT":"351","PY":"595","QA":"974","RE":"262","RO":"40","RS":"381","RU":"7:8","RW":"250","SA":"966","SE":"46","SG":"65","SI":"386",
    "SK":"421","SM":"378:-","SN":"221","SY":"963","TG":"228","TH":"66","TN":"216","TR":"90","TW":"886","TZ":"255","UA":"380","UG":"256",
    "US":"1","UY":"598","UZ":"998","VA":"39:-","VE":"58","VN":"84","WF":"681","XK":"383","YT":"262","ZA":"27"
  }'::jsonb
$fn$;
revoke execute on function public.country_calling_codes() from public, anon, authenticated;
comment on function public.country_calling_codes() is 'The telephone calling code of each country, by its two letters.';

-- A telephone number as it is compared: international (+33612345678) when it says its country or [p_country] does, else its
-- digits. Null for one of fewer than six digits: an extension is shared by too many.
create or replace function public.phone_compared(p_phone text, p_country text)
returns text language plpgsql immutable set search_path = public as $fn$
declare
  -- "+33 (0)6 12" writes the zero of the national form as well
  v_raw text := btrim(replace(coalesce(p_phone, ''), '(0)', ''));
  v_digits text := regexp_replace(v_raw, '[^0-9]', '', 'g');
  v_country text := upper(btrim(coalesce(p_country, '')));
  v_dial text := public.country_calling_codes() ->> v_country;
  v_code text := split_part(v_dial, ':', 1);
  v_trunk text := coalesce(nullif(split_part(v_dial, ':', 2), ''), '0');
  v_whole text;
begin
  if length(v_digits) < 6 then return null; end if;
  if v_raw like '+%' then
    v_whole := v_digits;
  elsif v_digits like '00%' then
    v_whole := substr(v_digits, 3);
  elsif v_code = '1' and v_digits like '011%' and length(v_digits) > 11 then
    v_whole := substr(v_digits, 4);
  elsif v_code is null then
    return v_digits;
  elsif v_digits not like '0%' and length(v_digits) >= 11 and starts_with(v_digits, v_code) then
    -- the international form with its plus left out
    v_whole := v_digits;
  else
    -- without what the national form begins with; an 8 is that only before a whole number of ten digits
    v_whole := v_code || case
      when starts_with(v_digits, v_trunk) and (v_trunk like '0%' or length(v_digits) = 11) then substr(v_digits, 1 + length(v_trunk))
      else v_digits end;
  end if;
  -- no number of the world is longer than fifteen digits
  if length(v_whole) not between 8 and 15 then return v_digits; end if;
  return '+' || v_whole;
end;
$fn$;
revoke execute on function public.phone_compared(text, text) from public, anon, authenticated;
comment on function public.phone_compared(text, text) is
  'A telephone number as it is compared: international when it can be read so, else its digits, null when very short.';

-- A name as it is compared: without accents, dots and signs, its words in one order, so that "MARTIN, Sophie" is "Sophie Martin".
create or replace function public.name_compared(p_name text)
returns text language sql immutable set search_path = public as $fn$
  select string_agg(w, ' ' order by w collate "C")
    from regexp_split_to_table(
           regexp_replace(replace(replace(public.template_search_fold(p_name), 'œ', 'oe'), 'ß', 'ss'), '[.''’]', '', 'g'),
           '[[:space:],;:/&()"_-]+') w
   where w <> ''
$fn$;
revoke execute on function public.name_compared(text) from public, anon, authenticated;
comment on function public.name_compared(text) is 'A name as it is compared: no accents, dots or signs, its words sorted.';

-- What a record is compared by, one word per fact: v| VAT number, r| registration number, e| e-mail address, p| telephone
-- number, zn| and zc| the name of a person and of a company with the postal code, n| and c| the name alone.
-- The tables below are indexed by it, so whoever writes one of them runs it and what it is made of: they ask no table and
-- never fail. A new rule here needs the indexes built again.
create or replace function public.person_compared_keys(p_first_name text, p_last_name text, p_company text, p_vat_id text,
  p_legal_id text, p_email text, p_phone text, p_postal_code text, p_country text)
returns text[] language sql immutable set search_path = public cost 500 as $fn$
  select array_remove(array[
           'v|' || case when f.vat ~ '^[A-Z]{2}' then regexp_replace(f.vat, '^GR', 'EL')
                        else regexp_replace(f.country, '^GR$', 'EL') || f.vat end,
           'r|' || f.legal, 'e|' || f.email, 'p|' || public.phone_compared(p_phone, p_country),
           'zn|' || f.person || '|' || f.postal, 'zc|' || f.company || '|' || f.postal,
           'n|' || f.person, 'c|' || f.company], null)
    from (select nullif(upper(regexp_replace(coalesce(p_vat_id, ''), '[^A-Za-z0-9]', '', 'g')), '') as vat,
                 upper(btrim(coalesce(p_country, ''))) as country,
                 nullif(upper(regexp_replace(coalesce(p_legal_id, ''), '[^A-Za-z0-9]', '', 'g')), '') as legal,
                 nullif(lower(btrim(coalesce(p_email, ''))), '') as email,
                 nullif(upper(regexp_replace(coalesce(p_postal_code, ''), '[^A-Za-z0-9]', '', 'g')), '') as postal,
                 public.name_compared(coalesce(p_first_name, '') || ' ' || coalesce(p_last_name, '')) as person,
                 public.name_compared(p_company) as company) f
$fn$;
revoke execute on function public.person_compared_keys(text, text, text, text, text, text, text, text, text) from public, anon;
grant execute on function public.country_calling_codes(), public.phone_compared(text, text), public.name_compared(text),
  public.template_search_fold(text) to authenticated, service_role;
grant execute on function public.person_compared_keys(text, text, text, text, text, text, text, text, text) to authenticated, service_role;
comment on function public.person_compared_keys(text, text, text, text, text, text, text, text, text) is
  'The cleaned facts a person or a company is compared by. The indexes of the compared tables are built on it.';

create index if not exists billing_parties_compared_idx on public.billing_parties using gin ((public.person_compared_keys(first_name, last_name, company, vat_id, legal_id, email, phone, postal_code, country_code)));
create index if not exists managed_identities_compared_idx on public.managed_identities using gin ((public.person_compared_keys(identity ->> 'first_name', identity ->> 'last_name', identity ->> 'company', identity ->> 'vat_id', identity ->> 'legal_id', identity ->> 'email', identity ->> 'phone', identity ->> 'postal_code', identity ->> 'country_code')));
create index if not exists profiles_compared_idx on public.profiles using gin ((public.person_compared_keys(case when btrim(coalesce(first_name, '') || coalesce(last_name, '')) = '' then display_name else first_name end, last_name, company, vat_id, legal_id, email, phone, postal_code, country_code)));
create index if not exists suppliers_compared_idx on public.suppliers using gin ((public.person_compared_keys(name, '', name, tax_id_entered, '', '', '', postal_code, country_code)));
create index if not exists session_practitioners_compared_idx on public.session_practitioners using gin ((public.person_compared_keys(display_name, '', '', '', '', '', '', '', '')));
create index if not exists customer_contacts_compared_idx on public.customer_contacts using gin ((public.person_compared_keys(name, '', '', '', '', email, phone, '', '')));
create index if not exists supplier_contacts_compared_idx on public.supplier_contacts using gin ((public.person_compared_keys(name, '', '', '', '', email, phone, '', '')));

-- The name the lists show: the account's own, or the one a record without an account was given. Whoever reads the name alone is
-- answered by it, and it can differ from the first and last name.
create index if not exists profiles_shown_name_idx on public.profiles using gin ((public.person_compared_keys(display_name, '', '', '', '', '', '', '', '')));
create index if not exists members_shown_name_idx on public.members using gin ((public.person_compared_keys(managed_name, '', '', '', '', '', '', '', '')));

-- A new index on an expression has no statistics until its table is analyzed, and is passed over without them: a question to
-- 10,000 customers took seventy times as long.
analyze public.billing_parties;
analyze public.members;
analyze public.managed_identities;
analyze public.profiles;
analyze public.suppliers;
analyze public.session_practitioners;
analyze public.customer_contacts;
analyze public.supplier_contacts;

-- How many records one question answers with: the likeliest first, and no more than a form shows below a field.
create or replace function public.same_person_hit_limit()
returns integer language sql immutable set search_path = public as $fn$ select 10 $fn$;
revoke execute on function public.same_person_hit_limit() from public, anon, authenticated;
comment on function public.same_person_hit_limit() is 'How many records same_person_v1 answers with.';

-- ── 2. two records told apart ────────────────────────────────────────────────────────────────────────────────────────

-- Two records somebody said are not the same. Ids only; [one] is the smaller of the two, so that a pair stands here once.
create table public.people_told_apart (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  one_kind text not null check (one_kind in ('member', 'teacher', 'supplier', 'customer_contact', 'supplier_contact')),
  one_id uuid not null,
  other_kind text not null check (other_kind in ('member', 'teacher', 'supplier', 'customer_contact', 'supplier_contact')),
  other_id uuid not null,
  unique (workspace_id, one_id, other_id),
  check (one_id < other_id)
);
create index people_told_apart_other_idx on public.people_told_apart (other_id);
create index people_told_apart_one_idx on public.people_told_apart (one_id);
select public.ensure_system_columns('people_told_apart');
select public.ensure_table_guards('public.people_told_apart', array['manageMembers'], null);
comment on table public.people_told_apart is
  'Two records of a business somebody said are not the same person or company, so that the question does not come again.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('people_told_apart', null);
-- END EXPORT TABLE ROWS

-- Lifts the pairs of a record that is gone, or of a member whose data were erased.
create or replace function public.people_told_apart_lift()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_id uuid;
begin
  if tg_table_name = 'client_record_disposals' then v_id := new.member_id; else v_id := old.id; end if;
  delete from public.people_told_apart where one_id = v_id or other_id = v_id;
  return null;
end;
$fn$;
revoke execute on function public.people_told_apart_lift() from public, anon, authenticated;
comment on function public.people_told_apart_lift() is 'Lifts the pairs told apart of a record that is deleted or erased.';

create trigger people_told_apart_lift after delete on public.members
  for each row execute function public.people_told_apart_lift();
create trigger people_told_apart_lift after delete on public.session_practitioners
  for each row execute function public.people_told_apart_lift();
create trigger people_told_apart_lift after delete on public.suppliers
  for each row execute function public.people_told_apart_lift();
create trigger people_told_apart_lift after delete on public.customer_contacts
  for each row execute function public.people_told_apart_lift();
create trigger people_told_apart_lift after delete on public.supplier_contacts
  for each row execute function public.people_told_apart_lift();
create trigger people_told_apart_lift after insert on public.client_record_disposals
  for each row when (new.record_id is null and new.cause = 'membership_erasure') execute function public.people_told_apart_lift();

-- ── 3. who may ask, and what they read ───────────────────────────────────────────────────────────────────────────────

-- Lets through whoever may make a customer, a member, a teacher, a supplier or a client at the desk, where that is on.
create or replace function public.same_person_guard(p_workspace uuid)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_off text;
  v_way record;
begin
  if auth.uid() is not null and not public.mcp_is_delegated() then
    for v_way in
      select * from (values
        (1, 'billingCustomers', public.has_permission(p_workspace, 'manageBillingCustomers')),
        (2, 'managedProfiles', public.has_permission(p_workspace, 'manageMembers')),
        (3, 'sessions', public.session_books_for_anyone(p_workspace) or public.has_permission(p_workspace, 'checkInSessions')
                        or public.has_permission(p_workspace, 'bookOwnAppointments')),
        (4, 'supplyExpenses', public.has_permission(p_workspace, 'manageBilling')
                              or public.has_permission(p_workspace, 'managePurchases')),
        (5, 'purchases', public.has_permission(p_workspace, 'manageBilling')
                         or public.has_permission(p_workspace, 'managePurchases'))) w(place, feature, allowed)
       order by place
    loop
      continue when not coalesce(v_way.allowed, false);
      if public.feature_effective(p_workspace, v_way.feature) then return; end if;
      v_off := coalesce(v_off, v_way.feature);
    end loop;
    -- they have a right, and what it is for is switched off
    if v_off is not null then perform public.require_feature(p_workspace, v_off); end if;
  end if;
  perform public.refuse('DKN01', null, 'asking who is here needs the right to make one of these records');
end;
$fn$;
revoke execute on function public.same_person_guard(uuid) from public, anon, authenticated;
comment on function public.same_person_guard(uuid) is
  'Refuses whoever may make none of the records a person can have: customer, member, client, teacher, supplier.';

-- Whether the caller reads the name of [p_member]: by the directory, by managing the members, or by the desk, which finds a
-- client by name as session_clients_v1 does. Somebody who left or asks to join is read by whoever manages the members.
create or replace function public.member_name_readable(p_member public.members)
returns boolean language sql stable security definer set search_path = public as $fn$
  select case
    when p_member.status in ('exited', 'pending') then public.has_permission(p_member.workspace_id, 'manageMembers')
    else (p_member.status <> 'customer' and (public.has_permission(p_member.workspace_id, 'viewDirectory')
                                             or public.has_permission(p_member.workspace_id, 'manageMembers')))
      or (public.feature_effective(p_member.workspace_id, 'sessions') and public.session_bookable(p_member.workspace_id, p_member.id)
          and (public.session_books_for_anyone(p_member.workspace_id)
               or ((public.has_permission(p_member.workspace_id, 'checkInSessions')
                    or public.has_permission(p_member.workspace_id, 'bookOwnAppointments'))
                   and public.session_client_is_mine(p_member.workspace_id, p_member.id)))) end
$fn$;
revoke execute on function public.member_name_readable(public.members) from public, anon, authenticated;
comment on function public.member_name_readable(public.members) is
  'Whether the caller reads the name of a member, a client or somebody who left.';

-- Whether a record of a person is one that is answered at all: no terminal, and nobody whose data were erased.
create or replace function public.member_is_somebody(p_member public.members)
returns boolean language sql stable security definer set search_path = public as $fn$
  select not p_member.is_kiosk and not (p_member.status in ('exited', 'pending') and public.member_erased(p_member.id))
$fn$;
revoke execute on function public.member_is_somebody(public.members) from public, anon, authenticated;
comment on function public.member_is_somebody(public.members) is
  'Whether a record stands for a person who can be named: no terminal, no erased member.';

-- Whether the caller reads the record [p_id] of [p_kind] in this business. An unknown one is answered like one they may not read.
create or replace function public.person_record_readable(p_workspace uuid, p_kind text, p_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select case p_kind
    when 'member' then exists (
      select 1 from public.members m
       where m.id = p_id and m.workspace_id = p_workspace and public.member_is_somebody(m)
         and (public.member_name_readable(m)
              or (public.billing_customers_readable(p_workspace)
                  and exists (select 1 from public.billing_parties b where b.member_id = m.id))
              or (m.status <> 'customer' and public.can_manage_managed_profile(m.id))
              or 'operational' = any (public.member_profile_purposes(p_workspace, m.user_id))
              or (m.status not in ('customer', 'pending') and public.has_permission(p_workspace, 'viewPersonalData'))))
    when 'teacher' then exists (
      select 1 from public.session_practitioners t where t.id = p_id and t.workspace_id = p_workspace
         and (public.has_permission(p_workspace, 'manageServices')
              or t.id in (select x.practitioner_id from public.session_teachers_v1(p_workspace) x)))
    when 'supplier' then exists (
      select 1 from public.suppliers s where s.id = p_id and s.workspace_id = p_workspace
         and s.workspace_id in (select public.workspaces_permitting(array['viewFinances', 'manageBilling', 'managePurchases'])))
    when 'supplier_contact' then exists (
      select 1 from public.supplier_contacts c where c.id = p_id and c.workspace_id = p_workspace
         and c.workspace_id in (select public.workspaces_permitting(array['viewFinances', 'manageBilling'])))
    when 'customer_contact' then public.billing_customers_readable(p_workspace)
      and public.feature_effective(p_workspace, 'salesOrders')
      and exists (select 1 from public.customer_contacts c join public.members m on m.id = c.member_id
                   where c.id = p_id and c.workspace_id = p_workspace and public.member_is_somebody(m))
    else false end
$fn$;
revoke execute on function public.person_record_readable(uuid, text, uuid) from public, anon, authenticated;
comment on function public.person_record_readable(uuid, text, uuid) is
  'Whether the caller reads this record of a person or a company, by the rule of its kind.';

-- ── 4. the question ──────────────────────────────────────────────────────────────────────────────────────────────────

-- Who is here already with the facts of [p_facts]: first_name, last_name, company, name (when the form has one field for
-- it), vat_id, legal_id, email, phone, postal_code, country_code, and party ('person' or 'company'; a company when it has a
-- company name). [p_kind] and [p_id] name the record a form has open, if any.
create or replace function public.same_person_v1(p_workspace uuid, p_facts jsonb, p_kind text default null, p_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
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
  perform public.same_person_guard(p_workspace);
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

  v_customers := public.billing_customers_readable(p_workspace);
  v_contacts := v_customers and public.feature_effective(p_workspace, 'salesOrders');
  v_personal := public.has_permission(p_workspace, 'viewPersonalData');
  v_members := public.has_permission(p_workspace, 'manageMembers');
  v_services := public.has_permission(p_workspace, 'manageServices');
  v_suppliers := p_workspace in (select public.workspaces_permitting(array['viewFinances', 'manageBilling', 'managePurchases']));
  v_supplier_contacts := p_workspace in (select public.workspaces_permitting(array['viewFinances', 'manageBilling']));

  with found as materialized (
    -- what each source knows of a person; [reads] is null where the caller does not read it, and then it counts for nothing
    select b.member_id, public.person_compared_keys(b.first_name, b.last_name, b.company, b.vat_id, b.legal_id, b.email, b.phone, b.postal_code, coalesce(nullif(btrim(b.country_code), ''), v_country)) as keys, 'all' as reads
      from public.billing_parties b
     where v_customers and b.workspace_id = p_workspace and public.person_compared_keys(b.first_name, b.last_name, b.company, b.vat_id, b.legal_id, b.email, b.phone, b.postal_code, b.country_code) && v_wide
    union all
    select i.member_id, public.person_compared_keys(i.identity ->> 'first_name', i.identity ->> 'last_name', i.identity ->> 'company', i.identity ->> 'vat_id', i.identity ->> 'legal_id', i.identity ->> 'email', i.identity ->> 'phone', i.identity ->> 'postal_code', coalesce(nullif(btrim(i.identity ->> 'country_code'), ''), v_country)),
           case when (m.status <> 'customer' or v_customers) and public.can_manage_managed_profile(m.id) then 'all' end
      from public.managed_identities i join public.members m on m.id = i.member_id
     where i.workspace_id = p_workspace and public.person_compared_keys(i.identity ->> 'first_name', i.identity ->> 'last_name', i.identity ->> 'company', i.identity ->> 'vat_id', i.identity ->> 'legal_id', i.identity ->> 'email', i.identity ->> 'phone', i.identity ->> 'postal_code', i.identity ->> 'country_code') && v_wide
    union all
    select m.id, public.person_compared_keys(case when btrim(coalesce(p.first_name, '') || coalesce(p.last_name, '')) = '' then p.display_name else p.first_name end, p.last_name, p.company, p.vat_id, p.legal_id, p.email, p.phone, p.postal_code, coalesce(nullif(btrim(p.country_code), ''), v_country)),
           case when 'operational' = any (public.member_profile_purposes(p_workspace, p.id)) then 'all' end
      from public.profiles p join public.members m on m.user_id = p.id and m.workspace_id = p_workspace
     where public.person_compared_keys(case when btrim(coalesce(p.first_name, '') || coalesce(p.last_name, '')) = '' then p.display_name else p.first_name end, p.last_name, p.company, p.vat_id, p.legal_id, p.email, p.phone, p.postal_code, p.country_code) && v_wide
    union all
    -- the address of the account, for whoever member_emails answers
    select m.id, array['e|' || lower(u.email)], 'all'
      from auth.users u join public.members m on m.user_id = u.id and m.workspace_id = p_workspace
     where v_personal and m.status <> 'pending' and u.is_sso_user = false
       and u.email = lower(btrim(coalesce(v_facts ->> 'email', '')))
    union all
    -- The name the lists show, for whoever reads that name: found by each of the places it can come from, then compared as it is
    -- shown. A company or another name of the same person is no part of it.
    select m.id, public.person_compared_keys(public.session_person_name(m), '', '', '', '', '', '', '', ''),
           case when public.member_name_readable(m)
                  or 'operational' = any (public.member_profile_purposes(p_workspace, m.user_id)) then 'all' end
      from (select a.id from public.profiles p join public.members a on a.user_id = p.id and a.workspace_id = p_workspace
             where public.person_compared_keys(p.display_name, '', '', '', '', '', '', '', '') && v_names
            union
            select a.id from public.members a
             where a.workspace_id = p_workspace and public.person_compared_keys(a.managed_name, '', '', '', '', '', '', '', '') && v_names
            union
            select b.member_id from public.billing_parties b
             where b.workspace_id = p_workspace and public.person_compared_keys(b.first_name, b.last_name, b.company, b.vat_id, b.legal_id, b.email, b.phone, b.postal_code, b.country_code) && v_names) s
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
        else public.can_manage_managed_profile(m.id) and btrim(coalesce(i.identity ->> 'company', '')) <> ''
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
           jsonb_build_object(
             'since', (case when (p.member).status = 'customer' and v_customers then (p.party).created_datetime
                            when (p.member).status <> 'customer' then (p.member).joined_at::timestamptz end at time zone v_zone)::date,
             'until', case when (p.member).status = 'exited' and (v_members or (p.party).member_id is not null)
                           then public.member_left_on(p.id) end,
             'archived', coalesce((p.member).status = 'customer' and (p.party).archived_at is not null, false),
             'one_time', v_customers and (p.member).one_time,
             'invoices', case when public.may_view_member_finances(p.id)
                              then (select count(*) from public.invoices i where i.member_id = p.id and i.workspace_id = p_workspace) end,
             'roles', to_jsonb(array_remove(array[
               case when (p.member).status <> 'customer' and (p.party).member_id is not null and (p.party).archived_at is null
                    then 'customer' end,
               case when v_services and exists (select 1 from public.session_practitioners t
                                                 where t.workspace_id = p_workspace and t.member_id = p.id and t.retired_at is null)
                    then 'teacher' end,
               case when v_suppliers and exists (select 1 from public.suppliers s
                                                  where s.workspace_id = p_workspace and s.person_id = (p.member).person_id)
                    then 'supplier' end], null))) as more
      from people p
    union all
    select 'teacher', t.id, public.person_compared_keys(t.display_name, '', '', '', '', '', '', '', ''), false, 'teacher', t.display_name,
           jsonb_build_object('archived', t.retired_at is not null)
      from public.session_practitioners t
     where t.workspace_id = p_workspace and public.person_compared_keys(t.display_name, '', '', '', '', '', '', '', '') && v_wide
       and (v_services or t.id in (select x.practitioner_id from public.session_teachers_v1(p_workspace) x))
       -- a teacher who is a member is answered once, as the member with that role
       and not (v_services and t.member_id is not null and t.retired_at is null
                and exists (select 1 from people p where p.id = t.member_id and cardinality(p.keys) > 0))
    union all
    -- a supplier has one name, of a person or of a company: it is taken for what the question is about
    select 'supplier', s.id, public.person_compared_keys(s.name, '', s.name, s.tax_id_entered, '', '', '', s.postal_code, coalesce(nullif(btrim(s.country_code), ''), v_country)), v_company, 'supplier', s.name,
           jsonb_build_object('since', (s.created_datetime at time zone v_zone)::date, 'archived', s.status <> 'active')
      from public.suppliers s
     where v_suppliers and s.workspace_id = p_workspace and public.person_compared_keys(s.name, '', s.name, s.tax_id_entered, '', '', '', s.postal_code, s.country_code) && v_wide
    union all
    select 'customer_contact', c.id, public.person_compared_keys(c.name, '', '', '', '', c.email, c.phone, '', coalesce(nullif(btrim(b.country_code), ''), v_country)), false, 'customer_contact', c.name,
           jsonb_build_object('archived', c.retired_at is not null, 'of', jsonb_build_object('kind', 'customer', 'id', m.id,
             'name', coalesce(nullif(btrim(b.company), ''), public.session_person_name(m))))
      from public.customer_contacts c join public.members m on m.id = c.member_id
      left join public.billing_parties b on b.member_id = m.id
     where v_contacts and c.workspace_id = p_workspace and public.person_compared_keys(c.name, '', '', '', '', c.email, c.phone, '', '') && v_wide and public.member_is_somebody(m)
    union all
    select 'supplier_contact', c.id, public.person_compared_keys(c.name, '', '', '', '', c.email, c.phone, '', coalesce(nullif(btrim(s.country_code), ''), v_country)), false, 'supplier_contact', c.name,
           jsonb_build_object('archived', c.retired_at is not null,
                              'of', jsonb_build_object('kind', 'supplier', 'id', s.id, 'name', s.name))
      from public.supplier_contacts c join public.suppliers s on s.id = c.supplier_id
     where v_supplier_contacts and c.workspace_id = p_workspace and public.person_compared_keys(c.name, '', '', '', '', c.email, c.phone, '', '') && v_wide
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
       and h.id is distinct from v_open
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
revoke execute on function public.same_person_v1(uuid, jsonb, text, uuid) from public, anon;
grant execute on function public.same_person_v1(uuid, jsonb, text, uuid) to authenticated;
comment on function public.same_person_v1(uuid, jsonb, text, uuid) is
  'Which records of the business are, or could be, the person or company of a form. Read only, and only what the caller reads.';

-- ── 5. it is somebody else ───────────────────────────────────────────────────────────────────────────────────────────

-- Remembers that the record [p_id] of [p_kind] is none of [p_others], a list of {kind, id} as same_person_v1 names them.
create or replace function public.people_tell_apart_v1(p_workspace uuid, p_kind text, p_id uuid, p_others jsonb, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text := md5(coalesce(p_workspace::text, '') || '|' || coalesce(p_kind, '') || '|' || coalesce(p_id::text, '') || '|'
                       || coalesce(p_others::text, ''));
  v_done jsonb;
  -- a customer, a client and somebody who left are rows of the members
  v_members constant text[] := array['member', 'customer', 'client', 'former_member'];
  v_kind text := case when p_kind = any (v_members) then 'member' else p_kind end;
  v_other jsonb;
  v_other_kind text;
  v_other_id uuid;
begin
  perform public.same_person_guard(p_workspace);
  v_done := public.request_begin(p_workspace, p_request_id, 'people_tell_apart', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;
  if jsonb_typeof(p_others) is distinct from 'array' then
    raise exception 'the records told apart are a list' using errcode = 'DKQ06', detail = 'others';
  end if;
  if jsonb_array_length(p_others) not between 1 and public.same_person_hit_limit() then
    raise exception 'one answer tells apart the records it was asked about' using errcode = 'DKQ06', detail = 'others';
  end if;
  if public.person_record_readable(p_workspace, v_kind, p_id) is not true then
    raise exception 'unknown record' using errcode = 'DKQ06', detail = 'record_id';
  end if;
  for v_other in select value from jsonb_array_elements(p_others) loop
    v_other_kind := case when v_other ->> 'kind' = any (v_members) then 'member' else v_other ->> 'kind' end;
    v_other_id := case when pg_input_is_valid(coalesce(v_other ->> 'id', ''), 'uuid') then (v_other ->> 'id')::uuid end;
    if v_other_id = p_id or public.person_record_readable(p_workspace, v_other_kind, v_other_id) is not true then
      raise exception 'unknown record' using errcode = 'DKQ06', detail = 'others';
    end if;
    insert into public.people_told_apart (workspace_id, one_kind, one_id, other_kind, other_id)
    values (p_workspace, case when p_id < v_other_id then v_kind else v_other_kind end, least(p_id, v_other_id),
            case when p_id < v_other_id then v_other_kind else v_kind end, greatest(p_id, v_other_id))
    on conflict (workspace_id, one_id, other_id) do nothing;
  end loop;
  return public.request_finish(p_workspace, p_request_id, 'people_tell_apart', v_digest,
                               jsonb_build_object('id', p_id, 'told_apart', jsonb_array_length(p_others)));
end;
$fn$;
revoke execute on function public.people_tell_apart_v1(uuid, text, uuid, jsonb, uuid) from public, anon;
grant execute on function public.people_tell_apart_v1(uuid, text, uuid, jsonb, uuid) to authenticated;
comment on function public.people_tell_apart_v1(uuid, text, uuid, jsonb, uuid) is
  'Remembers that a record is not the same person or company as others, so that the question does not come again.';

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1434);
