-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release prints a named fact it does not know as it prints any other, and shows an invoice without VAT with the reason it froze)
--
-- Goods sent to another country are sold without VAT when every fact the law asks for is there.
--
--   * goods_abroad_answer says so, or names what is missing; quote, order and invoice read that one answer.
--   * Which countries have the rule stands in the tax reference: the sentence of a country is its rule. France and Germany begin.
--   * The invoice freezes the facts it was decided on, and the day the sale is stated on; the return and the list read that day.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- Restates the function [p_function] with each pair [old, new] of [p_pairs] put in; an anchor that is not there exactly once stops the file.
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    v := pg_temp.anchor_replace(v, p_pairs[i][1], p_pairs[i][2]);
    if v is null then raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409'; end if;
  end loop;
  execute v;
end
$fn$;

-- ── the rule of a country and its sentence ──────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('exemption_text', 'DE', 'goods_export', '1900-01-01', '{"regime":"goods_export","text":"Steuerfreie Ausfuhrlieferung (§ 4 Nr. 1 Buchst. a, § 6 UStG)."}'::jsonb, '§ 4 no. 1 a, § 6 (1), § 14 (4) no. 8 UStG: a note that the sale is free of VAT, no fixed wording; not confirmed by a professional', false),
('exemption_text', 'DE', 'goods_union', '1900-01-01', '{"regime":"goods_union","text":"Steuerfreie innergemeinschaftliche Lieferung (§ 4 Nr. 1 Buchst. b, § 6a UStG)."}'::jsonb, '§ 4 no. 1 b, § 6a (1), § 14 (4) no. 8, § 14a (3) UStG: a note that the sale is free of VAT, no fixed wording; not confirmed by a professional', false),
('exemption_text', 'FR', 'goods_export', '1900-01-01', '{"regime":"goods_export","text":"Exonération de TVA, article 262 I du CGI (exportation)."}'::jsonb, 'CGI art. 262, I; BOI-TVA-CHAMP-30-30-10-10, § 1, 30; BOI-TVA-DECLA-30-20-20-10, § 490, 500; not confirmed by a professional', false),
('exemption_text', 'FR', 'goods_union', '1900-01-01', '{"regime":"goods_union","text":"Exonération de TVA, article 262 ter I du CGI (livraison intracommunautaire)."}'::jsonb, 'CGI art. 262 ter, I; BOI-TVA-CHAMP-30-20-10, § 10, 50, 100; BOI-TVA-DECLA-30-20-20-10, § 490, 500; not confirmed by a professional', false),
('issuing_gate', 'AX', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6: the Åland Islands; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'BL', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'DE', 'goods_arrival_confirmation', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, '§ 17a, 17b UStDV: the confirmation of the buyer that the goods arrived in the other member state is enough alone; without this row two papers of two independent issuers; not confirmed by a professional', false),
('issuing_gate', 'DE', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false,"outside_vat_postal_codes":["27498","78266"]}'::jsonb, 'Directive 2006/112/EC, art. 6; § 1 (2) UStG: Helgoland and Büsingen; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'DE', 'goods_union_next_month', '1900-01-01', '{"supported":true,"requires_tax_number":false,"national_channel_required":false}'::jsonb, '§ 13 (1) no. 6 UStG: with the invoice, at the latest at the end of the month after the delivery; without this row the 15th of that month (Directive 2006/112/EC, art. 67); not confirmed by a professional', false),
('issuing_gate', 'ES', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false,"outside_vat_postal_codes":["35","38","51","52"]}'::jsonb, 'Directive 2006/112/EC, art. 6: the Canary Islands, Ceuta and Melilla; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'FI', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false,"outside_vat_postal_codes":["22"]}'::jsonb, 'Directive 2006/112/EC, art. 6: the Åland Islands; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'FR', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false,"outside_vat_postal_codes":["97","98"]}'::jsonb, 'Directive 2006/112/EC, art. 6, 7; CGI art. 294: the overseas departments and collectivities, and Monaco (98000); goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'GB', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false,"outside_vat_postal_codes":["BT"]}'::jsonb, 'Protocol on Ireland and Northern Ireland, art. 8: goods in Northern Ireland follow the rules of the Union; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'GF', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'GP', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'GR', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false,"outside_vat_postal_codes":["63086"]}'::jsonb, 'Directive 2006/112/EC, art. 6: Mount Athos; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'IT', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false,"outside_vat_postal_codes":["23041","22061"]}'::jsonb, 'Directive 2006/112/EC, art. 6: Livigno and Campione d''Italia; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'MC', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 7: Monaco counts as France; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'MF', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'MQ', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'NC', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'PF', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'PM', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'RE', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'TF', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'WF', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false),
('issuing_gate', 'YT', 'goods_territory', '1900-01-01', '{"supported":false,"requires_tax_number":false,"national_channel_required":false}'::jsonb, 'Directive 2006/112/EC, art. 6; CGI art. 294: a French territory with rules of its own; goods to and from there are not free of VAT here until somebody read their rules; not confirmed by a professional', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- The sentence that frees goods of a seller in [p_country] sent the way [p_kind] (union, export) on the day [p_on]; null where the
-- country has no rule here. A country's own row counts, never the general one.
create function public.goods_free_mention(p_country text, p_kind text, p_on date) returns text
language sql stable security definer set search_path = public as $fn$
  select t.value ->> 'text' from public.tax_reference t
   where t.domain = 'exemption_text' and t.key = 'goods_' || p_kind and t.country = public.eu_country_code(p_country)
     and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on)
   order by t.valid_from desc limit 1;
$fn$;
revoke execute on function public.goods_free_mention(text, text, date) from public, anon, authenticated;

-- The last day a sale inside the Union of a seller in [p_country] is stated on when its goods were delivered on [p_delivered]: the
-- 15th of the next month, or the end of it where the tax reference says so for the country.
create function public.goods_union_last_day(p_country text, p_delivered date) returns date
language sql stable security definer set search_path = public as $fn$
  select (date_trunc('month', p_delivered::timestamp) + case when exists (
           select 1 from public.tax_reference t
            where t.domain = 'issuing_gate' and t.key = 'goods_union_next_month' and t.country = public.eu_country_code(p_country)
              and t.value ->> 'supported' = 'true' and t.valid_from <= p_delivered and (t.valid_to is null or t.valid_to > p_delivered))
         then make_interval(months => 2, days => -1) else make_interval(months => 1, days => 14) end)::date;
$fn$;
revoke execute on function public.goods_union_last_day(text, date) from public, anon, authenticated;

-- What the postal code [p_postal] says on the day [p_on] about a place in [p_country]: 'open' where the tax reference names it as a
-- place whose rules for goods nobody read so far (a part of a member state outside its VAT, or a place outside a member state that
-- counts as inside), 'asked' where the country has such places and the code is missing or is none of that country, and 'settled'
-- everywhere else. People write codes with blanks, dashes and the country in front, so only letters and digits count, and the
-- country's own sign is taken off.
create function public.goods_place_state(p_country text, p_postal text, p_on date) returns text
language sql stable security definer set search_path = public as $fn$
  select case
      when r.value is null then 'settled'
      when r.codes is null then 'open'
      -- where the places have codes of digits the country has codes of five digits; the others are British ones, and those can
      -- begin like a sign of one letter (E1, G1), so only the whole sign is taken off them
      when r.digits and n.code !~ ('^(' || c.country || '|' || left(c.country, 1) || ')?[0-9]{5}$') then 'asked'
      when exists (select 1 from unnest(r.codes) o where starts_with(case when r.digits then right(n.code, 5) else regexp_replace(n.code, '^' || c.country, '') end, o))
        then 'open'
      when not r.digits and n.code !~ ('^(' || c.country || ')?[A-Z]{1,2}[0-9][A-Z0-9]?[0-9][A-Z]{2}$') then 'asked'
      else 'settled' end
    from (select public.eu_country_code(p_country) country, upper(regexp_replace(coalesce(p_postal, ''), '[^A-Za-z0-9]', '', 'g')) code) c
    -- the second sign some countries have is read as the first
    cross join lateral (select case when c.country = 'FI' then regexp_replace(c.code, '^AX', 'FI') when c.country = 'GR' then regexp_replace(c.code, '^EL', 'GR')
                                    when c.country = 'GB' then regexp_replace(c.code, '^UK', 'GB') else c.code end code) n
    left join lateral (select x.value, x.codes, not exists (select 1 from unnest(x.codes) o where o !~ '^[0-9]+$') digits
                         from (select t.value, case when t.value ? 'outside_vat_postal_codes'
                                                    then array(select jsonb_array_elements_text(t.value -> 'outside_vat_postal_codes')) end codes
                                 from public.tax_reference t
                                where t.domain = 'issuing_gate' and t.key = 'goods_territory' and t.country = c.country
                                  -- without a day the row that stays in force counts, never no row
                                  and t.valid_from <= coalesce(p_on, 'infinity') and (t.valid_to is null or t.valid_to > coalesce(p_on, 'infinity'))
                                order by t.valid_from desc limit 1) x) r on true;
$fn$;
revoke execute on function public.goods_place_state(text, text, date) from public, anon, authenticated;

-- ── the VAT numbers of a customer ─────────────────────────────────────────────────────────────────────────────────────────
-- What the checking service answered is kept as members keeps it for the first number.
create table public.customer_vat_numbers (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  country text not null check (public.country_code_ok(country, false)),
  vat_id text not null check (vat_id = btrim(vat_id) and char_length(vat_id) between 4 and 40),
  vies_vat_id text,
  vies_status text check (vies_status in ('valid', 'invalid', 'unavailable')),
  vies_consultation text,
  vies_checked_at timestamptz,
  vies_detail text,
  unique (member_id, country),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
comment on table public.customer_vat_numbers is
  'The VAT numbers a customer has beside the first one of its record, one for each country, each with the last answer of the checking service. Written only by its functions.';
select public.ensure_system_columns('customer_vat_numbers');
select public.ensure_table_guards('public.customer_vat_numbers', array['issueInvoices', 'viewFinances', 'manageBillingCustomers']);

-- Only the checking function writes what the service answered, as members_vies_guard has it; a changed number loses its answer.
create function public.customer_vat_numbers_vies_guard() returns trigger
language plpgsql set search_path = public as $fn$
begin
  if coalesce(current_setting('deskilo.vies', true), '') = 'record' then return new; end if;
  if tg_op = 'UPDATE' and old.vat_id = new.vat_id then
    new.vies_vat_id := old.vies_vat_id; new.vies_status := old.vies_status; new.vies_consultation := old.vies_consultation;
    new.vies_checked_at := old.vies_checked_at; new.vies_detail := old.vies_detail;
  else
    new.vies_vat_id := null; new.vies_status := null; new.vies_consultation := null; new.vies_checked_at := null; new.vies_detail := null;
  end if;
  return new;
end
$fn$;
revoke execute on function public.customer_vat_numbers_vies_guard() from public, anon, authenticated;
create trigger customer_vat_numbers_vies_guard before insert or update on public.customer_vat_numbers
  for each row execute function public.customer_vat_numbers_vies_guard();

-- The country a VAT number names itself, by the one code of that country; '' for a number without one.
create function public.vat_id_country(p_vat_id text) returns text
language sql stable set search_path = public as $fn$
  select public.eu_country_code(public.vies_vat_parts(p_vat_id, '') ->> 'country');
$fn$;
revoke execute on function public.vat_id_country(text) from public, anon, authenticated;

-- The VAT numbers of the customer [p_subject]: the first one of its record, then those of other countries. A further number of a
-- country the first one took over later is passed over.
create function public.customer_vat_numbers_of(p_workspace_id uuid, p_subject uuid)
returns table (id uuid, vat_id text, country text, is_first boolean)
language sql stable security definer set search_path = public as $fn$
  with own as (select btrim(b ->> 'vat_id') v, public.eu_country_code(public.vies_vat_parts(b ->> 'vat_id', b ->> 'country') ->> 'country') c
                 from public.standalone_invoice_buyer(p_workspace_id, p_subject) b)
  select null::uuid, o.v, o.c, true from own o where o.v <> ''
  union all
  select n.id, n.vat_id, n.country, false from public.customer_vat_numbers n
   where n.workspace_id = p_workspace_id and n.member_id = p_subject and not exists (select 1 from own o where o.v <> '' and o.c = n.country);
$fn$;
revoke execute on function public.customer_vat_numbers_of(uuid, uuid) from public, anon, authenticated;

-- a joined record takes the numbers it has none for: one country has one number, and the record that stays keeps its own
insert into public.member_column_decisions (table_name, column_name, decision, kind, moves_when, reason) values
('customer_vat_numbers', 'member_id', 'moves', 'vat_numbers',
 'not exists (select 1 from public.customer_vat_numbers_of(t.workspace_id, $2) o where o.country = t.country)',
 'the numbers go with the customer; for a country both records have a number of, the one of the record that stays holds');
select public.member_column_guards_set();

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('customer_vat_numbers', null);
-- END EXPORT TABLE ROWS

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('customer_vat_numbers', 'customer_vat_numbers', 'member_id', 'member_in_workspace');
-- END PERSONAL EXPORT ROWS

-- Whether who asks may write the VAT numbers of the customer [p_subject]: whoever may write the first one, so also the person
-- whose own profile holds it.
create function public.customer_vat_may(p_workspace_id uuid, p_subject uuid) returns boolean
language sql stable security definer set search_path = public as $fn$
  select not public.mcp_is_delegated() and case o when 'person' then exists (select 1 from public.members m
                       where m.id = p_subject and m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
                     else public.customer_record_may(p_workspace_id, p_subject, o) end
    from public.customer_record_owner(p_workspace_id, p_subject) o;
$fn$;
revoke execute on function public.customer_vat_may(uuid, uuid) from public, anon, authenticated;

-- The further VAT numbers of the customer [p_subject] with their checks, the country of the first one, and whether who asks may
-- change them.
create function public.customer_vat_numbers_v1(p_workspace_id uuid, p_subject uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_may boolean := coalesce(public.customer_vat_may(p_workspace_id, p_subject), false);
begin
  if not v_may and not (public.has_permission(p_workspace_id, 'issueInvoices') or public.has_permission(p_workspace_id, 'viewFinances')
                        or public.billing_customers_readable(p_workspace_id)) then
    raise exception 'reading the VAT numbers of a customer needs its own right' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('may', v_may,
    'first_country', coalesce((select n.country from public.customer_vat_numbers_of(p_workspace_id, p_subject) n where n.is_first), ''),
    'numbers', (select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'vat_id', n.vat_id, 'country', n.country, 'vies_vat_id', n.vies_vat_id,
                  'vies_status', n.vies_status, 'vies_consultation', n.vies_consultation, 'vies_checked_at', n.vies_checked_at,
                  'vies_detail', n.vies_detail) order by n.country collate "C"), '[]'::jsonb)
                  from public.customer_vat_numbers n where n.workspace_id = p_workspace_id and n.member_id = p_subject));
end
$fn$;
revoke execute on function public.customer_vat_numbers_v1(uuid, uuid) from public, anon;
grant execute on function public.customer_vat_numbers_v1(uuid, uuid) to authenticated;

-- Keeps [p_vat_id] as the number the customer [p_subject] has in the country the number names; one that stood there is replaced.
-- The country of the first number has that one only. Answers like customer_vat_numbers_v1.
create function public.save_customer_vat_number_v1(p_workspace_id uuid, p_subject uuid, p_vat_id text) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_vat text := btrim(coalesce(p_vat_id, ''));
  v_country text := public.vat_id_country(p_vat_id);
begin
  if public.customer_vat_may(p_workspace_id, p_subject) is not true then
    raise exception 'writing the VAT numbers of a customer needs its own right' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'standaloneInvoicing');
  -- the customer is held, so two saves for one country follow each other
  perform 1 from public.members m where m.id = p_subject and m.workspace_id = p_workspace_id and public.customer_record_kept(m) for update;
  if not found then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  if char_length(v_vat) > 40 or coalesce(v_country, '') = '' or public.country_known(v_country, 'postal') is not true
     or char_length(public.vies_vat_parts(v_vat, '') ->> 'number') < 2 then
    raise exception 'a VAT number begins with the two letters of its country' using errcode = 'DKU25', detail = 'country';
  end if;
  if exists (select 1 from public.customer_vat_numbers_of(p_workspace_id, p_subject) n where n.is_first and n.country = v_country) then
    raise exception 'the first VAT number of the customer is of this country' using errcode = 'DKU25', detail = 'first';
  end if;
  insert into public.customer_vat_numbers (workspace_id, member_id, country, vat_id) values (p_workspace_id, p_subject, v_country, v_vat)
  on conflict (member_id, country) do update set vat_id = excluded.vat_id;
  return public.customer_vat_numbers_v1(p_workspace_id, p_subject);
end
$fn$;
revoke execute on function public.save_customer_vat_number_v1(uuid, uuid, text) from public, anon;
grant execute on function public.save_customer_vat_number_v1(uuid, uuid, text) to authenticated;

-- Removes the further number [p_number_id] of the customer [p_subject]; an invoice that used it holds its own copy. One that is
-- gone already is no error.
create function public.remove_customer_vat_number_v1(p_workspace_id uuid, p_subject uuid, p_number_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $fn$
begin
  if public.customer_vat_may(p_workspace_id, p_subject) is not true then
    raise exception 'writing the VAT numbers of a customer needs its own right' using errcode = 'DKN01';
  end if;
  delete from public.customer_vat_numbers n where n.id = p_number_id and n.workspace_id = p_workspace_id and n.member_id = p_subject;
  return public.customer_vat_numbers_v1(p_workspace_id, p_subject);
end
$fn$;
revoke execute on function public.remove_customer_vat_number_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.remove_customer_vat_number_v1(uuid, uuid, uuid) to authenticated;

-- Deletes the further VAT numbers of the member [p_member] with their answers. No request keeps an answer that holds one: saving,
-- checking and removing a number are no kept requests.
create function public.customer_vat_numbers_erase(p_workspace_id uuid, p_member uuid) returns void
language sql security definer set search_path = public as $fn$
  delete from public.customer_vat_numbers where workspace_id = p_workspace_id and member_id = p_member;
$fn$;
revoke execute on function public.customer_vat_numbers_erase(uuid, uuid) from public, anon, authenticated;

-- they go with the customer: when its records are erased, and when a one-time customer that nothing refers to is released
select pg_temp.patch('public.member_records_erase(uuid,uuid)', array[array[
  $o$    perform public.customer_addresses_erase(p_workspace, v_id);$o$,
  $n$    perform public.customer_addresses_erase(p_workspace, v_id);
    perform public.customer_vat_numbers_erase(p_workspace, v_id);$n$]]);
select pg_temp.patch('public.one_time_customer_release(uuid,uuid)', array[array[
  $o$       -- the party and the addresses are the customer's own and go with it
       and c.conrelid not in ('public.billing_parties'::regclass, 'public.customer_addresses'::regclass)$o$,
  $n$       -- the party, the addresses and the VAT numbers are the customer's own and go with it
       and c.conrelid not in ('public.billing_parties'::regclass, 'public.customer_addresses'::regclass, 'public.customer_vat_numbers'::regclass)$n$], array[
  $o$  perform public.customer_addresses_erase(p_workspace, p_member);$o$,
  $n$  perform public.customer_addresses_erase(p_workspace, p_member);
  perform public.customer_vat_numbers_erase(p_workspace, p_member);$n$]]);

-- The last answer of the checking service for the number [p_vat_id] of the customer [p_member_id], whichever of its numbers it is;
-- null when this very number was never asked about.
create function public.customer_vat_check(p_member_id uuid, p_vat_id text) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('vat_id', c.vies_vat_id, 'status', c.vies_status, 'consultation', coalesce(c.vies_consultation, ''),
                            'checked_at', c.vies_checked_at)
    from (select 0 i, m.vies_vat_id, m.vies_status, m.vies_consultation, m.vies_checked_at from public.members m where m.id = p_member_id
          union all
          select 1, n.vies_vat_id, n.vies_status, n.vies_consultation, n.vies_checked_at from public.customer_vat_numbers n
           where n.member_id = p_member_id) c
   where c.vies_status is not null and btrim(coalesce(p_vat_id, '')) <> ''
     and public.vies_vat_parts(c.vies_vat_id, '') = public.vies_vat_parts(p_vat_id, '')
   -- a number that was the first one can be a further one now: the newest answer about it holds, whichever row it stands on
   order by c.vies_checked_at desc nulls last, c.i limit 1;
$fn$;
revoke execute on function public.customer_vat_check(uuid, text) from public, anon, authenticated;

-- restates 0404: a further number is evidence as the first one is
create or replace function public.member_vies_verified(p_member_id uuid, p_vat_id text) returns boolean
language sql stable security definer set search_path = public as $fn$
  select coalesce((select c ->> 'status' = 'valid' and (c ->> 'checked_at')::timestamptz > now()
                     - make_interval(days => (public.setting_value(m.workspace_id, 'vat.vies_evidence_days') #>> '{}')::int)
                     from public.members m cross join public.customer_vat_check(p_member_id, p_vat_id) c where m.id = p_member_id), false);
$fn$;
revoke execute on function public.member_vies_verified(uuid, text) from public, anon, authenticated;

select pg_temp.patch('public.invoice_legal_snapshot(uuid,uuid,jsonb)', array[array[
  $o$  if v_vies.vies_status is not null
     and nullif(btrim(p_parties #>> '{buyer,vat_id}'), '') is not null
     and public.vies_vat_parts(v_vies.vies_vat_id, '')
         = public.vies_vat_parts(p_parties #>> '{buyer,vat_id}', '') then
    v_body := v_body || jsonb_build_object('vies', jsonb_build_object(
      'vat_id', v_vies.vies_vat_id,
      'status', v_vies.vies_status,
      'consultation', coalesce(v_vies.vies_consultation, ''),
      'checked_at', v_vies.vies_checked_at));
  end if;$o$,
  $n$  v_body := v_body || coalesce((select jsonb_build_object('vies', c) from public.customer_vat_check(p_member_id, p_parties #>> '{buyer,vat_id}') c
                                 where c is not null), '{}'::jsonb);$n$]]);

drop function public.vies_check_subject(uuid, uuid);
-- What the checking service is asked about the member [p_member_id]: its first VAT number, or the further one [p_number_id].
create function public.vies_check_subject(p_workspace_id uuid, p_member_id uuid, p_number_id uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_member public.members;
  v_workspace public.workspaces;
  v_site public.sites;
  v_vat text;
  v_country text;
  v_seller_vat text;
  v_seller_country text;
  v_buyer jsonb;
  v_seller jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed to check VAT numbers' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'viesVerification');
  select * into v_member from public.members
   where id = p_member_id and workspace_id = p_workspace_id;
  if v_member.id is null then raise exception 'unknown member' using errcode = 'DKU04'; end if;
  select * into v_workspace from public.workspaces where id = p_workspace_id;
  -- the number the invoice reads, so that of a billing customer too
  select b ->> 'vat_id', b ->> 'country' into v_vat, v_country from public.standalone_invoice_buyer(p_workspace_id, v_member.id) b;
  if p_number_id is not null then
    -- a further number names its own country
    v_vat := (select n.vat_id from public.customer_vat_numbers n where n.id = p_number_id and n.member_id = v_member.id);
    v_country := '';
  end if;
  v_site := public.document_site_for_member(v_member.id);
  v_seller_vat := case when v_site.id is not null and not v_site.is_default and v_site.vat_id <> ''
                       then v_site.vat_id else coalesce(v_workspace.vat_id, '') end;
  v_seller_country := case when v_site.id is not null and not v_site.is_default and v_site.country_code <> ''
                           then v_site.country_code else v_workspace.country_code end;
  v_buyer := public.vies_vat_parts(v_vat, v_country);
  v_seller := public.vies_vat_parts(v_seller_vat, v_seller_country);
  return jsonb_build_object(
    'vat_id', btrim(v_vat),
    'country_code', v_buyer ->> 'country',
    'number', v_buyer ->> 'number',
    'requester_country', v_seller ->> 'country',
    'requester_number', v_seller ->> 'number');
end;
$fn$;
revoke execute on function public.vies_check_subject(uuid, uuid, uuid) from public, anon;
grant execute on function public.vies_check_subject(uuid, uuid, uuid) to authenticated;

drop function public.record_vies_check(uuid, text, text, text, text);
-- Keeps what the checking service answered about [p_vat_id]: with the first number of the member, or with the further one
-- [p_number_id] while that still is the number asked about.
create function public.record_vies_check(p_member_id uuid, p_vat_id text, p_status text, p_consultation text, p_detail text,
                                         p_number_id uuid default null) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_row public.members;
  v_number public.customer_vat_numbers;
begin
  -- The service role carries no user: a signed-in caller never records.
  if auth.uid() is not null then
    raise exception 'only the vies-check function records a VIES answer' using errcode = 'DKN01';
  end if;
  if p_status not in ('valid', 'invalid', 'unavailable') then
    raise exception 'unknown VIES status' using errcode = 'DKU25';
  end if;
  perform set_config('deskilo.vies', 'record', true);
  if p_number_id is not null then
    update public.customer_vat_numbers n
       set vies_vat_id = left(btrim(coalesce(p_vat_id, '')), 40), vies_status = p_status,
           vies_consultation = left(btrim(coalesce(p_consultation, '')), 80), vies_checked_at = now(),
           vies_detail = left(btrim(coalesce(p_detail, '')), 200)
     where n.id = p_number_id and n.member_id = p_member_id and n.vat_id = p_vat_id
    returning * into v_number;
    perform set_config('deskilo.vies', '', true);
    if v_number.id is null then raise exception 'this is no number of the customer any more' using errcode = 'DKU04'; end if;
    return jsonb_build_object('vat_id', v_number.vies_vat_id, 'status', v_number.vies_status, 'consultation', v_number.vies_consultation,
                              'checked_at', v_number.vies_checked_at, 'detail', v_number.vies_detail);
  end if;
  update public.members
     set vies_vat_id = left(btrim(coalesce(p_vat_id, '')), 40),
         vies_status = p_status,
         vies_consultation = left(btrim(coalesce(p_consultation, '')), 80),
         vies_checked_at = now(),
         vies_detail = left(btrim(coalesce(p_detail, '')), 200)
   where id = p_member_id
  returning * into v_row;
  perform set_config('deskilo.vies', '', true);
  if v_row.id is null then raise exception 'unknown member' using errcode = 'DKU04'; end if;
  return jsonb_build_object(
    'vat_id', v_row.vies_vat_id, 'status', v_row.vies_status,
    'consultation', v_row.vies_consultation, 'checked_at', v_row.vies_checked_at,
    'detail', v_row.vies_detail);
end;
$fn$;
revoke execute on function public.record_vies_check(uuid, text, text, text, text, uuid) from public, anon, authenticated;
grant execute on function public.record_vies_check(uuid, text, text, text, text, uuid) to service_role;

-- The header [p_header] of a quote or an order for the customer [p_subject] with the VAT number that was chosen for it: only one
-- the customer has. A header that does not name the key comes back as it is.
create function public.document_vat_id_clean(p_workspace_id uuid, p_subject uuid, p_header jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_chosen text;
begin
  if nullif(p_header -> 'buyer_vat_id', 'null'::jsonb) is null then return p_header; end if;
  select n.vat_id into v_chosen from public.customer_vat_numbers_of(p_workspace_id, p_subject) n
   where jsonb_typeof(p_header -> 'buyer_vat_id') = 'string'
     and public.vies_vat_parts(n.vat_id, n.country) = public.vies_vat_parts(p_header ->> 'buyer_vat_id', n.country) limit 1;
  if v_chosen is null then
    raise exception 'a document names a VAT number its customer has' using errcode = 'DKQ06', detail = 'buyer_vat_id';
  end if;
  return p_header || jsonb_build_object('buyer_vat_id', v_chosen);
end
$fn$;
revoke execute on function public.document_vat_id_clean(uuid, uuid, jsonb) from public, anon, authenticated;

-- The VAT number a document sells with: the one chosen in its header [p_header] while the customer still has it, else the one of the
-- only other country its goods go to ([p_to] holds where they go, [p_seller] is the seller's), else the first.
create function public.document_vat_id(p_workspace_id uuid, p_subject uuid, p_header jsonb, p_seller text, p_to text[]) returns text
language sql stable security definer set search_path = public as $fn$
  select coalesce((select n.vat_id from public.customer_vat_numbers_of(p_workspace_id, p_subject) n
    cross join (select case when count(distinct t) = 1 then min(t) end t from unnest(p_to) t where t <> p_seller and t <> '') o
    order by (p_header ->> 'buyer_vat_id' is not null and public.vies_vat_parts(n.vat_id, n.country) = public.vies_vat_parts(p_header ->> 'buyer_vat_id', n.country)) desc,
             n.country is not distinct from o.t desc, n.is_first desc, n.country collate "C" limit 1), '');
$fn$;
revoke execute on function public.document_vat_id(uuid, uuid, jsonb, text, text[]) from public, anon, authenticated;

-- ── who sends the goods ─────────────────────────────────────────────────────────────────────────────────────────────────
-- The header [p_header] of a quote or an order with the way of its goods checked: who sends them, and for goods the customer
-- collects the country they go to. A header that does not name the key comes back as it is.
create function public.goods_way_clean(p_header jsonb) returns jsonb
language plpgsql stable set search_path = public as $fn$
declare
  v_way jsonb := nullif(p_header -> 'goods_way', 'null'::jsonb);
  v_to text := public.eu_country_code(v_way ->> 'to');
begin
  if v_way is null then return p_header; end if;
  if jsonb_typeof(v_way) <> 'object' or v_way - 'sender' - 'to' <> '{}'::jsonb then
    raise exception 'the way of goods is who sends them and where they go' using errcode = 'DKQ06', detail = 'goods_way';
  end if;
  if coalesce(v_way ->> 'sender', '') not in ('', 'business', 'customer', 'carrier_business', 'carrier_customer') then
    raise exception 'say who sends the goods' using errcode = 'DKQ06', detail = 'goods_way_sender';
  end if;
  if v_to <> '' and public.country_known(v_to, 'postal') is not true then
    raise exception 'say which country the goods go to' using errcode = 'DKQ06', detail = 'goods_way_to';
  end if;
  return p_header || jsonb_build_object('goods_way', jsonb_strip_nulls(jsonb_build_object(
    'sender', nullif(v_way ->> 'sender', ''), 'to', nullif(v_to, ''))));
end
$fn$;
revoke execute on function public.goods_way_clean(jsonb) from public, anon, authenticated;

select pg_temp.patch('public.document_handover_clean(jsonb)', array[array[
  $o$  p_header := public.delivery_term_clean(p_header);$o$,
  $n$  p_header := public.goods_way_clean(public.delivery_term_clean(p_header));$n$]]);
select pg_temp.patch('public.customer_quote_header_clean(uuid,jsonb)', array[array[
  $o$ - 'delivery_term'$o$, $n$ - 'delivery_term' - 'goods_way' - 'buyer_vat_id'$n$]]);
select pg_temp.patch('public.customer_order_header_clean(uuid,jsonb)', array[array[
  $o$ - 'delivery_term'$o$, $n$ - 'delivery_term' - 'goods_way' - 'buyer_vat_id'$n$]]);
-- the customer of the document is known where it is saved, so the chosen number is checked there
select pg_temp.patch('public.save_customer_quote_draft_v1(uuid,uuid,integer,uuid,date,date,text,text,text,jsonb,jsonb)', array[array[
  $o$  v_header := public.customer_quote_header_clean(p_workspace_id, p_header);$o$,
  $n$  v_header := public.document_vat_id_clean(p_workspace_id, p_subject, public.customer_quote_header_clean(p_workspace_id, p_header));$n$]]);
select pg_temp.patch('public.save_customer_order_draft_core(uuid,uuid,uuid,integer,uuid,date,date,text,text,jsonb,jsonb,jsonb,uuid)', array[array[
  $o$  v_header := public.customer_order_contact_set(p_workspace_id, p_subject, v_header);$o$,
  $n$  v_header := public.document_vat_id_clean(p_workspace_id, p_subject, public.customer_order_contact_set(p_workspace_id, p_subject, v_header));$n$]]);
select pg_temp.patch('public.create_order_from_quote_v1(uuid,uuid)', array[array[
  $o$            || case when v_rev.header ? 'delivery_term'$o$,
  $n$            || case when v_rev.header ? 'goods_way'
                    then jsonb_build_object('goods_way', v_rev.header -> 'goods_way') else '{}'::jsonb end
            || case when v_rev.header ? 'buyer_vat_id'
                    then jsonb_build_object('buyer_vat_id', v_rev.header -> 'buyer_vat_id') else '{}'::jsonb end
            || case when v_rev.header ? 'delivery_term'$n$]]);

-- Who sends the goods of the header [p_header]: what a person said, or the one sender of its delivery term. Null when nobody
-- said it, when the term leaves two, and when what was said does not fit the term.
create function public.goods_way_sender(p_header jsonb) returns text
language sql immutable set search_path = public as $fn$
  select case when t is null then s when s is null then case when jsonb_array_length(t) = 1 then t ->> 0 end when t ? s then s end
    from (select nullif(p_header #>> '{goods_way,sender}', '') s, public.delivery_terms() -> (p_header #>> '{delivery_term,code}') t) x;
$fn$;
revoke execute on function public.goods_way_sender(jsonb) from public, anon, authenticated;

-- what the form chooses from: the numbers the customer has, the first one first
select pg_temp.patch('public.goods_abroad_facts(uuid,uuid)', array[array[
  $o$    'treatment', b ->> 'vat_treatment',$o$,
  $n$    'vat_ids', (select coalesce(jsonb_agg(jsonb_build_object('vat_id', n.vat_id, 'country', n.country)
                                           order by n.is_first desc, n.country collate "C"), '[]'::jsonb)
                  from public.customer_vat_numbers_of(p_workspace_id, p_subject) n),
    'treatment', b ->> 'vat_treatment',$n$]]);

-- ── the one answer ──────────────────────────────────────────────────────────────────────────────────────────────────────
-- What the answer for goods to a customer abroad starts from, beside the ways of the lines: whether the seller's country has
-- the rules, the regime, whether the customer is a business, its VAT number with the state of its check, who sends the goods.
-- [p_sale] can hand in another number (vat_id), says that the check must be of today (on_day) and that a deposit is asked (deposit).
create function public.goods_sale_facts(p_workspace_id uuid, p_subject uuid, p_header jsonb, p_seller text, p_sale jsonb) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'union', public.goods_free_mention(p_seller, 'union', x.today) is not null,
    'export', public.goods_free_mention(p_seller, 'export', x.today) is not null,
    'on', x.today, 'regime', x.vat_regime, 'capacity', public.invoice_legal_snapshot(p_workspace_id, p_subject, '{}'::jsonb) ->> 'buyer_capacity',
    'vat_id', x.number, 'sender', public.goods_way_sender(p_header), 'deposit', coalesce((p_sale ->> 'deposit')::boolean, false),
    'checked_on', x.day, 'consultation', coalesce(x.c ->> 'consultation', ''),
    'check', case
      when x.c is null then 'none'
      when x.c ->> 'status' = 'unavailable' then 'no_answer'
      when x.c ->> 'status' <> 'valid' then 'invalid'
      when coalesce((p_sale ->> 'on_day')::boolean, false) and x.day <> x.today then 'old'
      when public.member_vies_verified(p_subject, x.number) then 'valid' else 'old' end)
    from (select y.*, c.c, ((c.c ->> 'checked_at')::timestamptz at time zone y.tz)::date as day from (select w.vat_regime, coalesce(nullif(w.timezone, ''), 'UTC') tz, public.workspace_today(w.id) today,
                 btrim(coalesce(p_sale ->> 'vat_id', public.standalone_invoice_buyer(p_workspace_id, p_subject) ->> 'vat_id', '')) number
            from public.workspaces w where w.id = p_workspace_id) y
          cross join lateral (select public.customer_vat_check(p_subject, y.number) c) c) x;
$fn$;
revoke execute on function public.goods_sale_facts(uuid, uuid, jsonb, text, jsonb) from public, anon, authenticated;

-- What keeps goods for a customer in [p_customer], sold from [p_seller], from being invoiced on the way [p_from] to [p_to], given the
-- facts [p_sale] of goods_sale_facts with the postal codes of both ends: every fact that is missing, or the one reason why it is
-- refused. Empty when they are free of VAT.
create function public.goods_free_missing(p_customer text, p_seller text, p_from text, p_to text, p_sale jsonb) returns text[]
language plpgsql stable set search_path = public as $fn$
declare
  v_missing text[] := '{}';
  v_from text := public.goods_place_state(p_from, p_sale ->> 'from_postal', (p_sale ->> 'on')::date);
  v_place text := public.goods_place_state(p_to, p_sale ->> 'to_postal', (p_sale ->> 'on')::date);
  v_number text := public.eu_country_code(public.vies_vat_parts(p_sale ->> 'vat_id', '') ->> 'country');
  v_union boolean := public.is_eu_country(p_to);
begin
  if p_to = '' or public.country_known(p_to, 'postal') is not true then return array['delivery_country']; end if;
  if coalesce((p_sale ->> 'deposit')::boolean, false) then return array['deposit']; end if;
  if 'open' in (v_from, v_place) then
    return array['territory'];
  end if;
  if p_sale ->> 'sender' is null then v_missing := array['sender']; end if;
  -- a place that may lie outside the VAT of its country is neither taken for a usual one nor refused: its code is asked for
  if v_from = 'asked' then v_missing := v_missing || 'from_postal_code'::text; end if;
  if v_place = 'asked' then v_missing := v_missing || 'postal_code'::text; end if;
  if not v_union then
    return case when p_sale ->> 'sender' in ('customer', 'carrier_customer') then array['sender_customer'] else v_missing end;
  end if;
  if p_sale ->> 'capacity' = 'consumer' then return array['private']; end if;
  -- goods that end in a third country may be a chain of three businesses, and nothing here can tell
  if p_customer <> p_to then return array['third_country']; end if;
  if coalesce(p_sale ->> 'capacity', '') <> 'business' then v_missing := v_missing || 'buyer_capacity'::text; end if;
  return v_missing || case
    when coalesce(p_sale ->> 'vat_id', '') = '' then array['buyer_vat_id']
    when v_number = p_seller then array['vat_id_home']
    when not public.is_eu_country(v_number) then array['vat_id_country']
    else case p_sale ->> 'check' when 'valid' then '{}'::text[] when 'invalid' then array['vat_id_invalid']
           when 'no_answer' then array['vat_check_no_answer'] else array['vat_check'] end end;
end
$fn$;
revoke execute on function public.goods_free_missing(text, text, text, text, jsonb) from public, anon, authenticated;

drop function public.goods_abroad_answer(text, text, text, text, text, boolean);
-- What can be said of goods for a customer in [p_customer], sold from [p_seller], that leave [p_from] and go to [p_to]; the
-- tables of the pgTAP files goods_abroad and goods_free_of_vat hold the cases. 'ok' takes the home VAT; 'free_union' and 'free_export'
-- are without VAT; 'customer_abroad' has no rule; the others name what is missing or why it is refused, the first of
-- goods_free_missing. Without the facts [p_sale] a customer abroad has no rule.
create function public.goods_abroad_answer(p_customer text, p_treatment text, p_seller text, p_from text, p_to text, p_said boolean,
                                           p_sale jsonb default null)
returns text language sql stable set search_path = public as $fn$
  select case
    when c = '' then 'customer_country'
    when coalesce(p_treatment, 'auto') not in ('auto', 'domestic') then 'customer_abroad'
    when c <> s and (p_sale is null or p_treatment = 'domestic' or p_sale ->> 'regime' is distinct from 'vat_registered' or f <> s
                     or not coalesce((p_sale ->> case when public.is_eu_country(t) or t = '' then 'union' else 'export' end)::boolean, false)
                     -- a private customer of another member state has a rule of its own, wherever the goods go inside the Union
                     or (t = s and p_sale ->> 'capacity' = 'consumer' and public.is_eu_country(c))) then 'customer_abroad'
    when c <> s and t <> s then coalesce((public.goods_free_missing(c, s, f, t, p_sale))[1],
                                         case when public.is_eu_country(t) then 'free_union' else 'free_export' end)
    when t = '' then 'delivery_country'
    when c = s and f = s and t = s then 'ok'
    when p_said then 'ok'
    else 'home_vat' end
    from (select public.eu_country_code(p_customer) c, public.eu_country_code(p_seller) s,
                 public.eu_country_code(p_from) f, public.eu_country_code(p_to) t) x;
$fn$;
revoke execute on function public.goods_abroad_answer(text, text, text, text, text, boolean, jsonb) from public, anon, authenticated;

-- The postal code of the place the goods of the business [p_workspace_id] leave from: that of the site of its sale place, else its own.
create function public.goods_sale_postal(p_workspace_id uuid) returns text
language sql stable security definer set search_path = public as $fn$
  select coalesce((select nullif(s.postal_code, '')
    from public.invoice_sale_place(p_workspace_id) p
    cross join lateral public.stock_place_stands(p.place_id) t
    join public.sites s on s.workspace_id = p_workspace_id and s.id = case t.kind
      when 'site' then t.id
      when 'level' then (select x.site_id from public.levels x where x.id = t.id)
      when 'office' then (select x.site_id from public.offices x where x.id = t.id)
      when 'desk' then (select x.site_id from public.desks x where x.id = t.id)
      when 'seat' then (select x.site_id from public.seats x where x.id = t.id) end
   limit 1), (select w.postal_code from public.workspaces w where w.id = p_workspace_id), '');
$fn$;
revoke execute on function public.goods_sale_postal(uuid) from public, anon, authenticated;

-- The postal code [p_postal] of a record whose town is [p_town] today, for the copy [p_copy] of it in a document: only while both name
-- the same town, without regard to case and blanks, or while the copy names none. Null otherwise, so that it is asked for.
create function public.goods_copy_postal(p_copy jsonb, p_town text, p_postal text) returns text
language sql immutable set search_path = public as $fn$
  select case when c.town = '' or c.town = lower(regexp_replace(coalesce(p_town, ''), '\s', '', 'g')) then p_postal end
    from (select lower(regexp_replace(coalesce(p_copy ->> 'city', ''), '\s', '', 'g')) town) c;
$fn$;
revoke execute on function public.goods_copy_postal(jsonb, text, text) from public, anon, authenticated;

drop function public.document_goods_abroad(uuid, uuid, jsonb, jsonb, uuid, uuid);
-- The answer for the goods of a document: its state (ok, open, refused), what is missing, each goods line with its way and all
-- that it lacks, and the records in force; with a delivery term also who sends the goods by it. Null without goods. A null
-- [p_header] is an invoice that knows no way: only its customer is asked about. Goods that are not delivered change hands where
-- they are, unless the document says where the customer takes them. [p_sale] is handed to goods_sale_facts.
create function public.document_goods_abroad(p_workspace_id uuid, p_subject uuid, p_header jsonb, p_lines jsonb, p_quote_id uuid, p_order_id uuid,
                                             p_sale jsonb default '{}'::jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_facts jsonb;
  v_sale jsonb;
  v_said jsonb;
  v_ways jsonb; -- the goods lines with the copy of their address and the country they go to
  v_lines jsonb;
  v_customer jsonb;
begin
  if not exists (select 1 from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
                  where e ->> 'supply' = 'goods') then return null; end if;
  v_facts := public.goods_abroad_facts(p_workspace_id, p_subject);
  if p_header is null then v_facts := v_facts || jsonb_build_object('from_country', v_facts -> 'seller_country'); end if;
  select jsonb_agg(jsonb_build_object('line_id', t.e -> 'line_id', 'no', t.i, 'd', x.d, 'goes', public.eu_country_code(case
                   when x.d is null then coalesce(nullif(p_header #>> '{goods_way,to}', ''), v_facts ->> 'from_country')
                   -- a country that was filled in is read again where it was missing
                   when x.d ? 'country_assumed' and x.d ->> 'source' = 'saved' then
                     (select a.country_code from public.customer_addresses a
                       where a.workspace_id = p_workspace_id and a.id::text = x.d ->> 'address_id')
                   when x.d ? 'country_assumed' then v_facts ->> 'customer_country'
                   else x.d ->> 'country_code' end)) order by t.i)
    into v_ways
    from jsonb_array_elements(p_lines) with ordinality t (e, i)
    cross join lateral (select public.document_line_destination(p_header, t.e) d) x
   where t.e ->> 'supply' = 'goods';
  if p_header is not null and v_facts ->> 'customer_country' <> v_facts ->> 'seller_country' then
    v_sale := public.goods_sale_facts(p_workspace_id, p_subject, p_header, v_facts ->> 'seller_country',
                jsonb_build_object('vat_id', public.document_vat_id(p_workspace_id, p_subject, p_header, v_facts ->> 'seller_country',
                  array(select e ->> 'goes' from jsonb_array_elements(v_ways) e))) || coalesce(p_sale, '{}'::jsonb))
              || jsonb_build_object('from_postal', public.goods_sale_postal(p_workspace_id));
    v_customer := public.standalone_invoice_buyer(p_workspace_id, p_subject);
  end if;
  v_said := public.goods_home_vat_said(p_quote_id, p_order_id);
  select jsonb_agg(jsonb_build_object('line_id', w.line_id, 'no', w.no, 'from', v_facts ->> 'from_country', 'to', w.goes,
           'address_id', w.d -> 'address_id', 'answer', a.answer)
           || case when v_sale is not null and a.answer not in ('ok', 'home_vat', 'customer_abroad', 'customer_country', 'free_union', 'free_export')
                   then jsonb_build_object('missing', to_jsonb(public.goods_free_missing(v_facts ->> 'customer_country', v_facts ->> 'seller_country',
                                                                v_facts ->> 'from_country', w.goes, a.sale))) else '{}'::jsonb end order by w.no)
    into v_lines
    from (select e -> 'line_id' line_id, (e ->> 'no')::integer "no", nullif(e -> 'd', 'null'::jsonb) d, e ->> 'goes' goes
            from jsonb_array_elements(v_ways) e) w
   -- a postal code that was filled in is read again where the copy in the document says none that can be used, in the same town
   cross join lateral (select v_sale || jsonb_build_object('to_postal', case
                                when w.d is not null and public.goods_place_state(w.goes, w.d ->> 'postal_code', null) <> 'asked' then w.d ->> 'postal_code'
                                when w.d ->> 'source' = 'saved' then
                                  (select public.goods_copy_postal(w.d, a.city, a.postal_code) from public.customer_addresses a
                                    where a.workspace_id = p_workspace_id and a.id::text = w.d ->> 'address_id' and public.eu_country_code(a.country_code) = w.goes)
                                when w.goes = v_facts ->> 'customer_country' then public.goods_copy_postal(w.d, v_customer ->> 'city', v_customer ->> 'postal_code')
                                else w.d ->> 'postal_code' end) sale) s
   cross join lateral (select s.sale, public.goods_abroad_answer(v_facts ->> 'customer_country', v_facts ->> 'treatment', v_facts ->> 'seller_country',
                         v_facts ->> 'from_country', w.goes,
                         v_said @> jsonb_build_array(jsonb_build_object('from', v_facts ->> 'from_country', 'to', w.goes)), s.sale) answer) a;
  return v_facts || jsonb_build_object('lines', v_lines, 'said', v_said,
    'needs', (select coalesce(jsonb_agg(distinct m collate "C" order by m collate "C"), '[]'::jsonb) from jsonb_array_elements(v_lines) l
               cross join lateral jsonb_array_elements_text(coalesce(l -> 'missing', jsonb_build_array(l -> 'answer'))) m
               where m not in ('ok', 'free_union', 'free_export', 'customer_abroad')),
    'state', case when exists (select 1 from jsonb_array_elements(v_lines) l
                                where l ->> 'answer' in ('customer_abroad', 'deposit', 'territory', 'sender_customer', 'private', 'third_country')) then 'refused'
                  when exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'answer' not in ('ok', 'free_union', 'free_export')) then 'open'
                  else 'ok' end)
    || case when p_header #>> '{delivery_term,code}' is not null and public.feature_effective(p_workspace_id, 'goodsDelivery') is true
            then jsonb_build_object('term', p_header -> 'delivery_term'
                   || jsonb_build_object('senders', public.delivery_terms() -> (p_header #>> '{delivery_term,code}'))) else '{}'::jsonb end
    -- what an invoice freezes of it; a page of a customer at home has none
    || case when v_sale is not null then jsonb_build_object('sale', v_sale - 'from_postal' - 'on' - 'regime' - 'union' - 'export') else '{}'::jsonb end;
end
$fn$;
revoke execute on function public.document_goods_abroad(uuid, uuid, jsonb, jsonb, uuid, uuid, jsonb) from public, anon, authenticated;

-- What the answer [p_answer] stops, in the names a refusal uses: the customer's country once, everything else by its line.
create or replace function public.goods_abroad_missing(p_answer jsonb) returns text[]
language sql immutable set search_path = public as $fn$
  select coalesce(array_agg(x.m order by x.n, x.o), '{}') from (
    select case w.word when 'customer_country' then 'goods_customer_country'
             when 'customer_abroad' then 'line_' || (l ->> 'no') || '_goods_cross_border'
             else 'line_' || (l ->> 'no') || '_goods_' || w.word end m, min((l ->> 'no')::integer) n, min(w.i) o
      from jsonb_array_elements(coalesce(p_answer -> 'lines', '[]'::jsonb)) l
     cross join lateral jsonb_array_elements_text(coalesce(l -> 'missing', jsonb_build_array(l -> 'answer'))) with ordinality w (word, i)
     where l ->> 'answer' not in ('ok', 'free_union', 'free_export') group by 1) x;
$fn$;
revoke execute on function public.goods_abroad_missing(jsonb) from public, anon, authenticated;

-- ── the invoice ─────────────────────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.patch('public.invoice_goods_abroad(public.standalone_invoice_drafts)', array[array[
  $o$                                      v_quote, v_order);$o$,
  $n$                                      v_quote, v_order,
                                      -- the number is checked on the day of the invoice, and a deposit has no rule
                                      jsonb_build_object('on_day', true, 'deposit', coalesce(p_draft.deposit_order_id, p_draft.deposit_quote_id) is not null));$n$]]);

-- What the line [p_line] of the answer [p_abroad] freezes when it is without VAT, for goods delivered on [p_delivered] and an invoice
-- of [p_issued]: which way, from, to, who sends them and the day of delivery; inside the Union also the day the sale is stated on.
create function public.goods_free_mark(p_abroad jsonb, p_answer text, p_to text, p_delivered date, p_issued date) returns jsonb
language sql stable set search_path = public as $fn$
  select jsonb_build_object('kind', substr(p_answer, 6), 'from', p_abroad ->> 'from_country', 'to', p_to,
                            'sender', p_abroad #>> '{sale,sender}', 'delivered_on', p_delivered)
         || case when p_answer = 'free_union' then jsonb_build_object('day',
                   least(p_issued, public.goods_union_last_day(p_abroad ->> 'seller_country', p_delivered))) else '{}'::jsonb end;
$fn$;
revoke execute on function public.goods_free_mark(jsonb, text, text, date, date) from public, anon, authenticated;

-- Whether the reason why the line [p_line] bears no VAT was settled line by line: work on a building abroad, or goods sent abroad.
create function public.invoice_line_vat_settled(p_line jsonb) returns boolean
language sql immutable set search_path = public as $fn$
  select p_line #>> '{commercial,place_country}' is not null or p_line #> '{commercial,tax_facts,free_of_vat}' is not null;
$fn$;
revoke execute on function public.invoice_line_vat_settled(jsonb) from public, anon, authenticated;

select pg_temp.patch('public.standalone_invoice_issue_core(uuid,public.members,public.standalone_invoice_drafts)', array[
  array[$o$  v_said jsonb;
begin$o$, $n$  v_said jsonb;
  v_apart text := coalesce(current_setting('deskilo.goods_abroad_apart', true), '');
  v_away boolean; -- whether the customer is in another country than the seller
  v_answer text; -- the answer for the goods line, or for the goods a delivery charge belongs to
  v_way jsonb;
begin$n$],
  array[$o$  if coalesce(current_setting('deskilo.goods_abroad_apart', true), '') <> '1' then$o$,
        $n$  v_away := public.eu_country_code(v_buyer_country) <> public.eu_country_code(v_seller_country);
  -- a dry run is told the ways of its document, and says itself what is missing
  if v_apart like '{%' then
    v_abroad := v_apart::jsonb;
    -- a rule that was agreed holds although the customer moved to the seller's country since
    v_away := v_away or exists (select 1 from jsonb_array_elements(v_abroad -> 'lines') l where l ->> 'answer' in ('free_union', 'free_export'));
  elsif v_apart <> '1' then$n$],
  array[$o$  v_capacity := coalesce(public.invoice_legal_snapshot($o$,
        $n$  -- a customer with a number in more than one country is invoiced with the one its document sells with
  if v_abroad #>> '{sale,vat_id}' is not null then v_buyer := v_buyer || jsonb_build_object('vat_id', v_abroad #> '{sale,vat_id}'); end if;
  v_capacity := coalesce(public.invoice_legal_snapshot($n$],
  array[$o$    v_supply := coalesce(v_in ->> 'supply', '');
    v_pct := 0;$o$,
        $n$    v_supply := coalesce(v_in ->> 'supply', '');
    v_pct := 0;
    v_answer := null;
    v_way := null;
    if v_away and v_supply = 'goods' then
      select l, l ->> 'answer' into v_way, v_answer from jsonb_array_elements(v_abroad -> 'lines') l where l -> 'line_id' = v_in -> 'line_id' limit 1;
    elsif v_away and public.invoice_charge_fact(v_in, p_draft.lines) #>> '{charge,with}' = 'goods' then
      -- a delivery charge is part of the price of the goods beside it, so it follows them; where they differ nobody splits it
      select jsonb_agg(l) -> 0, case when count(distinct l ->> 'answer') = 1 then min(l ->> 'answer') end into v_way, v_answer
        from jsonb_array_elements(v_abroad -> 'lines') l
        join jsonb_array_elements(p_draft.lines) d on d -> 'line_id' = l -> 'line_id';
      if v_way is not null and v_answer is null then
        v_missing := v_missing || ('line_' || v_idx || '_goods_charge');
        continue;
      end if;
    end if;$n$],
  array[$o$                                                       v_buyer_country, v_treatment);$o$,
        $n$                                                       -- goods that have an answer are refused by it, not by the country
                                                       case when coalesce(v_answer, 'customer_abroad') <> 'customer_abroad'
                                                            then v_seller_country else v_buyer_country end, v_treatment);$n$],
  array[$o$    v_cat := case when v_supply in ('general', 'property', 'goods') then$o$,
        $n$    v_cat := case when v_answer = 'free_union' then 'K' when v_answer = 'free_export' then 'G' when v_answer is not null then ''
              when v_supply in ('general', 'property', 'goods') then$n$],
  array[$o$           and (l ->> 'from' <> v_abroad ->> 'seller_country' or l ->> 'to' <> v_abroad ->> 'seller_country') limit 1;$o$,
        $n$           and (v_away or l ->> 'from' <> v_abroad ->> 'seller_country' or l ->> 'to' <> v_abroad ->> 'seller_country') limit 1;$n$],
  array[$o$      v_out := jsonb_set(v_out, '{line,commercial}', (v_out #> '{line,commercial}') || public.invoice_charge_fact(v_in, p_draft.lines));$o$,
        $n$      if v_answer in ('free_union', 'free_export') then
        v_out := jsonb_set(v_out, '{line,commercial,tax_facts}', coalesce(v_out #> '{line,commercial,tax_facts}', '{}'::jsonb)
          || jsonb_build_object('free_of_vat', public.goods_free_mark(v_abroad, v_answer, v_way ->> 'to', p_draft.service_date,
                                                                      public.workspace_today(p_workspace_id))));
      end if;
      v_out := jsonb_set(v_out, '{line,commercial}', (v_out #> '{line,commercial}') || public.invoice_charge_fact(v_in, p_draft.lines));$n$],
  array[$o$                        public.vat_zero_exemption_reason(p_workspace_id, v_tp))
                 else '{}'::jsonb end$o$,
        $n$                        public.vat_zero_exemption_reason(p_workspace_id, v_tp))
                 -- the sentence that frees the goods is the one of their day
                 when exists (select 1 from jsonb_array_elements(v_lines) l
                               where l ->> 'vat_category' = g.cat and l #> '{commercial,tax_facts,free_of_vat}' is not null)
                 then jsonb_build_object('exemption_reason',
                        public.goods_free_mention(v_seller_country, case g.cat when 'K' then 'union' else 'export' end, v_tp))
                 else '{}'::jsonb end$n$],
  array[$o$  v_essentials := public.invoice_essentials_missing(p_workspace_id, v_subject.id, v_parties, v_vat_totals);$o$,
        $n$  -- the number the goods are free with, and what the checking service answered on the day
  if exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' = 'K') then
    v_parties := v_parties || jsonb_build_object('goods_vat_check', jsonb_build_object(
      'vat_id', v_abroad #>> '{sale,vat_id}', 'status', v_abroad #>> '{sale,check}', 'checked_on', v_abroad #>> '{sale,checked_on}',
      'consultation', v_abroad #>> '{sale,consultation}'));
  end if;
  v_essentials := public.invoice_essentials_missing(p_workspace_id, v_subject.id, v_parties, v_vat_totals);$n$],
  array[$o$l ->> 'vat_category' in ('AE', 'G') and l #>> '{commercial,place_country}' is not null)$o$,
        $n$l ->> 'vat_category' in ('AE', 'G') and public.invoice_line_vat_settled(l))$n$],
  array[$o$where l #>> '{commercial,place_country}' is null
                      and (l ->> 'vat_category' = 'G'$o$,
        $n$where not public.invoice_line_vat_settled(l)
                      and (l ->> 'vat_category' = 'G'$n$],
  array[$o$l ->> 'vat_category' in ('G', 'E')
                       and l #>> '{commercial,place_country}' is null)$o$,
        $n$l ->> 'vat_category' in ('G', 'E')
                       and not public.invoice_line_vat_settled(l))$n$]]);

-- The answer [p_answer] for the goods of an order with the VAT rule that its confirmation froze in [p_frozen]: a line that is
-- frozen there keeps its rule, whatever the customer, its number or the ways say today, because what was agreed has a price. A
-- line that is not there keeps the answer of today with all that it lacks.
create function public.goods_rule_kept(p_answer jsonb, p_frozen jsonb) returns jsonb
language sql immutable set search_path = public as $fn$
  select case when p_answer is null then null else p_answer || jsonb_build_object('lines', (
      select jsonb_agg(case when k.line is null then a.l else (a.l - 'missing') || jsonb_strip_nulls(jsonb_build_object(
               'answer', case k.mark ->> 'kind' when 'union' then 'free_union' when 'export' then 'free_export' else 'ok' end,
               'to', k.mark ->> 'to')) end order by a.i)
        from jsonb_array_elements(p_answer -> 'lines') with ordinality a (l, i)
        -- the frozen lines stand in the order of the lines they were worked out from
        left join lateral (select f.line, f.line #> '{commercial,tax_facts,free_of_vat}' mark
                             from jsonb_array_elements(p_frozen -> 'lines_input') with ordinality n (e, i)
                            cross join lateral (select p_frozen -> 'lines' -> (n.i::integer - 1) line) f
                            where n.e ->> 'line_id' = a.l ->> 'line_id' and f.line is not null limit 1) k on true))
    || coalesce((select jsonb_build_object('sale', coalesce(p_answer -> 'sale', '{}'::jsonb)
                                                   || jsonb_build_object('sender', f #> '{commercial,tax_facts,free_of_vat,sender}'))
                   from jsonb_array_elements(p_frozen -> 'lines') f
                  where f #> '{commercial,tax_facts,free_of_vat,sender}' is not null limit 1), '{}'::jsonb) end;
$fn$;
revoke execute on function public.goods_rule_kept(jsonb, jsonb) from public, anon, authenticated;

-- ── a dry run knows the ways of its document ────────────────────────────────────────────────────────────────────────────
drop function public.customer_quote_dry_run(uuid, public.members, uuid, jsonb, date);
-- What the lines [p_lines] of a document come to on the day [p_on], worked out by the issuer and rolled back. [p_abroad] is the
-- answer for its goods, so that goods sent abroad count without VAT; what it lacks stands under 'missing', so that no caller can
-- drop it. Without an answer the goods count as those of an invoice that knows no way: only the customer is asked about.
create function public.customer_quote_dry_run(p_workspace uuid, p_actor public.members, p_subject uuid, p_lines jsonb, p_on date,
                                              p_abroad jsonb default null) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_draft public.standalone_invoice_drafts;
  v_id uuid;
  v_inv public.invoices;
  v_detail text;
  v_abroad jsonb := coalesce(p_abroad, public.document_goods_abroad(p_workspace, p_subject, null, p_lines, null, null));
begin
  v_draft := jsonb_populate_record(null::public.standalone_invoice_drafts, jsonb_build_object(
    'id', gen_random_uuid(), 'workspace_id', p_workspace, 'subject_member_id', p_subject,
    'revision', 1, 'status', 'draft', 'service_date', p_on,
    'due_on', greatest(p_on, public.workspace_today(p_workspace)) + 30, 'buyer_reference', '', 'purchase_order', '',
    'lines', p_lines));
  begin
    perform set_config('deskilo.goods_abroad_apart', coalesce((v_abroad - 'said' - 'term')::text, '1'), true);
    v_id := public.standalone_invoice_issue_core(p_workspace, p_actor, v_draft);
    select * into v_inv from public.invoices where id = v_id;
    raise exception using message = 'dry run', errcode = 'DKI02', detail = jsonb_build_object(
      'lines', v_inv.lines, 'vat_totals', v_inv.vat_totals, 'total_cents', v_inv.total_cents,
      'currency', v_inv.currency)::text;
  exception
    when sqlstate 'DKI01' then
      get stacked diagnostics v_detail = pg_exception_detail;
      return public.goods_abroad_joined(jsonb_build_object('missing', to_jsonb(string_to_array(v_detail, ',')), 'result', null), v_abroad);
    when sqlstate 'DKI02' then
      get stacked diagnostics v_detail = pg_exception_detail;
      return public.goods_abroad_joined(jsonb_build_object('missing', '[]'::jsonb, 'result', v_detail::jsonb), v_abroad);
  end;
end
$fn$;
revoke execute on function public.customer_quote_dry_run(uuid, public.members, uuid, jsonb, date, jsonb) from public, anon, authenticated;

select pg_temp.patch('public.confirm_customer_order_v1(uuid,uuid,integer,integer)', array[array[
  $o$                                         v_rev.lines, v_rev.ordered_on);$o$,
  $n$                                         v_rev.lines, v_rev.ordered_on,
                                         -- a return takes the VAT rule of the order it returns
                                         case when v_o.order_type = 'return' then public.goods_rule_kept(v_abroad, (
                                                select r.frozen from public.customer_order_revisions r
                                                 where r.order_id = v_o.returns_order_id and r.status = 'confirmed' and r.superseded_at is null))
                                              else v_abroad end);$n$], array[
  $o$  if v_o.order_type <> 'return' then
    v_dry := public.goods_abroad_joined(v_dry, public.document_goods_abroad(p_workspace_id, v_o.subject_member_id,
                                                                                v_rev.header, v_rev.lines, null, v_o.id));
  end if;
$o$, $n$$n$], array[
  $o$  v_dry := public.customer_quote_dry_run($o$,
  $n$  v_abroad := public.document_goods_abroad(p_workspace_id, v_o.subject_member_id, v_rev.header, v_rev.lines, null, v_o.id);
  v_dry := public.customer_quote_dry_run($n$], array[
  $o$  v_frozen jsonb;$o$, $n$  v_frozen jsonb;
  v_abroad jsonb; -- the answer of today for the goods$n$]]);
select pg_temp.patch('public.send_customer_quote_v1(uuid,uuid,integer,integer)', array[array[
  $o$                                         v_rev.lines, v_rev.issued_on);$o$,
  $n$                                         v_rev.lines, v_rev.issued_on,
                                         public.document_goods_abroad(p_workspace_id, v_q.subject_member_id, v_rev.header, v_rev.lines, v_q.id, null));$n$], array[
  $o$  v_dry := public.goods_abroad_joined(v_dry, public.document_goods_abroad(p_workspace_id, v_q.subject_member_id,
                                                                              v_rev.header, v_rev.lines, v_q.id, null));
$o$, $n$$n$]]);
select pg_temp.patch('public.customer_order_rest_worked(public.members,public.customer_orders,public.customer_order_revisions)', array[array[
  $o$v_lines, p_rev.ordered_on);
  if$o$,
  $n$v_lines, p_rev.ordered_on,
    -- what was delivered keeps the VAT rule the order was confirmed with; an invoice asks about the customer again
    public.goods_rule_kept(public.document_goods_abroad(p_order.workspace_id, p_order.subject_member_id, p_rev.header, v_lines, null, p_order.id),
                           p_rev.frozen));
  if$n$]]);

-- ── the return ──────────────────────────────────────────────────────────────────────────────────────────────────────────
-- goods sold inside the Union are stated on the day their line froze, whatever the money or the rule of the document says
select pg_temp.patch('public.vat_goods_due(jsonb,date,boolean)', array[array[
  $o$           case when l #>> '{commercial,deposit,role}' is null$o$,
  $n$           case when l #>> '{commercial,tax_facts,free_of_vat,day}' is not null then (l #>> '{commercial,tax_facts,free_of_vat,day}')::date
                when l #>> '{commercial,deposit,role}' is null$n$]]);
select pg_temp.patch('public.vat_return_parts(uuid,date,date)', array[
  array[$o$    if inv.legal_snapshot ->> 'vat_exigibility_goods' = 'delivery' then$o$,
        $n$    v_delivery := coalesce(inv.legal_snapshot ->> 'vat_exigibility_goods' = 'delivery', false);
    if v_delivery or exists (select 1 from jsonb_array_elements(inv.lines) l where l ->> 'vat_category' = 'K') then$n$],
  array[$o$from jsonb_array_elements(inv.lines) l where not public.invoice_line_abroad(l)), '-infinity', false) g;$o$,
        $n$from jsonb_array_elements(inv.lines) l where not public.invoice_line_abroad(l)
              -- the day of goods sold inside the Union is theirs alone
              and coalesce(l ->> 'vat_category', '') <> 'K'), '-infinity', false) g;$n$],
  array[$o$                 where not public.invoice_line_abroad(l)) x$o$,
        $n$                 where not public.invoice_line_abroad(l) and (v_delivery or l ->> 'vat_category' = 'K')) x$n$],
  array[$o$  v_goods_day date; -- the day of goods that name none$o$,
        $n$  v_goods_day date; -- the day of goods that name none
  v_delivery boolean; -- whether every goods line of the document falls due with its delivery$n$]]);

-- ── the proofs ──────────────────────────────────────────────────────────────────────────────────────────────────────────
-- The papers a business holds for goods it invoiced without VAT, one row for each. No file is kept, and no customer is named: the
-- record belongs to the invoice and stays with it.
create table public.goods_proof_records (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  invoice_id uuid not null,
  -- the country the goods it proves went to: one invoice can hold goods for several
  country_to text not null check (country_to ~ '^[A-Z]{2}$'),
  kind text not null check (kind in ('transport', 'carrier_invoice', 'insurance', 'payment', 'authority', 'warehouse',
                                     'customer_statement', 'arrival_confirmation', 'exit_certificate', 'other_accepted')),
  issuer text not null check (char_length(btrim(issuer)) between 2 and 200),
  reference text not null check (char_length(reference) <= 100),
  paper_on date not null,
  note text not null default '' check (char_length(note) <= 500),
  recorded_by_member_id uuid not null,
  recorded_on date not null,
  recorded_at timestamptz not null default clock_timestamp(),
  withdrawn_by_member_id uuid,
  withdrawn_on date,
  withdrawn_reason text check (char_length(btrim(withdrawn_reason)) between 3 and 500),
  check (num_nulls(withdrawn_by_member_id, withdrawn_on, withdrawn_reason) in (0, 3)),
  foreign key (workspace_id, invoice_id) references public.invoices (workspace_id, id) on delete cascade
);
comment on table public.goods_proof_records is
  'The transport and customs papers of goods invoiced without VAT: kind, issuer, number, day, a note and who recorded it. Only added to; a wrong entry is withdrawn once, with a reason, and stays. The papers themselves are kept outside.';
create index goods_proof_records_invoice on public.goods_proof_records (invoice_id);
-- the few invoices that hold goods without VAT are found without reading the lines of all the others
create index invoices_goods_free_of_vat on public.invoices (workspace_id)
  where lines @> '[{"commercial": {"tax_facts": {"free_of_vat": {}}}}]'::jsonb;
select public.ensure_system_columns('goods_proof_records');
select public.ensure_table_guards('public.goods_proof_records', array['issueInvoices', 'viewFinances']);

-- Keeps a record as it was written: it is withdrawn once and goes only with its invoice or its business.
create function public.goods_proof_records_append_only() returns trigger
language plpgsql set search_path = public as $fn$
declare
  c_withdrawal constant text[] := array['withdrawn_by_member_id', 'withdrawn_on', 'withdrawn_reason', 'modified_datetime', 'modified_by_user'];
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.invoices i where i.id = old.invoice_id) then return old; end if;
  if tg_op = 'UPDATE' and old.withdrawn_on is null and new.withdrawn_on is not null
     and to_jsonb(new) - c_withdrawal = to_jsonb(old) - c_withdrawal then
    return new;
  end if;
  raise exception 'a recorded paper is never changed or deleted, only withdrawn' using errcode = 'DKQ25', detail = 'append_only';
end
$fn$;
revoke execute on function public.goods_proof_records_append_only() from public, anon, authenticated;
create trigger goods_proof_records_append_only before update or delete on public.goods_proof_records
  for each row execute function public.goods_proof_records_append_only();

-- a joined record keeps who recorded a paper and who withdrew it
insert into public.member_column_decisions (table_name, column_name, decision, reason) values
('goods_proof_records', 'recorded_by_member_id', 'stays', 'says who did it, not whose it is'),
('goods_proof_records', 'withdrawn_by_member_id', 'stays', 'says who did it, not whose it is');
select public.member_column_guards_set();

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('goods_proof_records', null);
-- END EXPORT TABLE ROWS

-- Whether a seller in [p_country] needs no other paper than the buyer's confirmation that the goods arrived, on the day [p_on].
create function public.goods_arrival_enough(p_country text, p_on date) returns boolean
language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.tax_reference t
                  where t.domain = 'issuing_gate' and t.key = 'goods_arrival_confirmation' and t.country = public.eu_country_code(p_country)
                    and t.value ->> 'supported' = 'true' and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on));
$fn$;
revoke execute on function public.goods_arrival_enough(text, date) from public, anon, authenticated;

-- What the papers [p_papers] (kind and issuer of each) still lack for goods that went the way [p_way] (union, export), sent by
-- [p_sender]; empty when they are complete. With [p_alone] the buyer's confirmation of arrival is enough. Whether two papers
-- agree is for the person who records them. The table of the pgTAP file goods_proofs holds the cases.
create function public.goods_proof_missing(p_way text, p_sender text, p_alone boolean, p_papers jsonb) returns text[]
language sql immutable set search_path = public as $fn$
  select case
      when p_way = 'export' then case when h.kinds && array['exit_certificate', 'other_accepted'] then '{}' else array['exit_certificate'] end
      when p_alone and 'arrival_confirmation' = any (h.kinds) then '{}'
      else case h.issuers when 0 then array['two_papers'] when 1 then array['second_paper'] else '{}' end
           || case when p_sender in ('customer', 'carrier_customer') and not 'customer_statement' = any (h.kinds)
                   then array['customer_statement'] else '{}' end end
    from (select coalesce(array_agg(p ->> 'kind'), '{}') kinds,
                 -- what the customer writes is no paper of an independent party
                 count(distinct lower(regexp_replace(p ->> 'issuer', '\s', '', 'g')))
                   filter (where p ->> 'kind' not in ('customer_statement', 'arrival_confirmation')) issuers
            from jsonb_array_elements(p_papers) p) h;
$fn$;
revoke execute on function public.goods_proof_missing(text, text, boolean, jsonb) from public, anon, authenticated;

-- The kinds of paper that can prove goods that went the way [p_way]; the buyer's confirmation of arrival only with [p_alone].
create function public.goods_proof_kinds(p_way text, p_alone boolean) returns text[]
language sql immutable set search_path = public as $fn$
  select case when p_way = 'export' then array['exit_certificate', 'other_accepted']
              else array['transport', 'carrier_invoice', 'insurance', 'payment', 'authority', 'warehouse', 'customer_statement']
                   || case when p_alone then array['arrival_confirmation'] else '{}' end end;
$fn$;
revoke execute on function public.goods_proof_kinds(text, boolean) from public, anon, authenticated;

-- Whether the invoice [p_invoice] still asks for proofs: no credit note, not cancelled and not credited in full.
create function public.goods_proofs_asked(p_invoice public.invoices) returns boolean
language sql stable security definer set search_path = public as $fn$
  select p_invoice.voided_at is null and p_invoice.credit_of_invoice_id is null and not (c.credited > 0 and c.credited >= p_invoice.total_cents)
    from (select coalesce(-sum(n.total_cents), 0) credited from public.invoices n
           where n.workspace_id = p_invoice.workspace_id and n.credit_of_invoice_id = p_invoice.id and n.voided_at is null) c;
$fn$;
revoke execute on function public.goods_proofs_asked(public.invoices) from public, anon, authenticated;

-- Each way goods without VAT of the invoice [p_invoice] went, with what its papers lack. The day is the 10th of the month after the
-- delivery inside the Union; for an export no time limit is known, so it is the day of the delivery and nothing is due.
create function public.goods_proof_ways(p_invoice public.invoices) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('kind', w.kind, 'from', w.goes_from, 'to', w.goes_to, 'sender', w.sender, 'delivered_on', w.delivered,
           'day', case when w.kind = 'union' then (date_trunc('month', w.delivered::timestamp) + make_interval(months => 1, days => 9))::date else w.delivered end,
           'due', w.kind = 'union', 'kinds', to_jsonb(public.goods_proof_kinds(w.kind, a.alone)),
           'missing', to_jsonb(public.goods_proof_missing(w.kind, w.sender, a.alone, (
             select coalesce(jsonb_agg(jsonb_build_object('kind', r.kind, 'issuer', r.issuer)), '[]'::jsonb) from public.goods_proof_records r
              where r.invoice_id = p_invoice.id and r.country_to = w.goes_to and r.withdrawn_on is null))))
           order by w.goes_to collate "C"), '[]'::jsonb)
    from (select distinct on (f ->> 'to') f ->> 'kind' kind, f ->> 'from' goes_from, f ->> 'to' goes_to, f ->> 'sender' sender, (f ->> 'delivered_on')::date delivered
            from jsonb_array_elements(p_invoice.lines) l cross join lateral (select l #> '{commercial,tax_facts,free_of_vat}' f) x
           where f is not null order by f ->> 'to', f ->> 'delivered_on') w
    cross join lateral (select public.goods_arrival_enough(w.goes_from, w.delivered) alone) a;
$fn$;
revoke execute on function public.goods_proof_ways(public.invoices) from public, anon, authenticated;

-- The name of the member [p_member_id] who recorded or withdrew a paper; '' where none is known any more.
create function public.goods_proof_member_name(p_member_id uuid) returns text
language sql stable security definer set search_path = public as $fn$
  select coalesce((select coalesce(nullif(public.profile_full_name(p), ''), p.display_name)
                     from public.members m join public.profiles p on p.id = m.user_id where m.id = p_member_id), '');
$fn$;
revoke execute on function public.goods_proof_member_name(uuid) from public, anon, authenticated;

-- What the page of the invoice [p_invoice] shows of its proofs: whether it still asks for them, each way and each recorded paper,
-- the withdrawn ones too.
create function public.goods_proofs_told(p_invoice public.invoices) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('may', public.has_permission(p_invoice.workspace_id, 'issueInvoices'), 'asks', public.goods_proofs_asked(p_invoice),
    'ways', public.goods_proof_ways(p_invoice),
    'records', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'to', r.country_to, 'kind', r.kind, 'issuer', r.issuer, 'reference', r.reference,
                  'paper_on', r.paper_on, 'note', r.note, 'by', public.goods_proof_member_name(r.recorded_by_member_id), 'on', r.recorded_on,
                  'withdrawn_by', public.goods_proof_member_name(r.withdrawn_by_member_id), 'withdrawn_on', r.withdrawn_on,
                  'withdrawn_reason', r.withdrawn_reason) order by r.recorded_at, r.id), '[]'::jsonb)
                  from public.goods_proof_records r where r.invoice_id = p_invoice.id));
$fn$;
revoke execute on function public.goods_proofs_told(public.invoices) from public, anon, authenticated;

-- The invoice [p_invoice_id] of the business, or a refusal in plain words.
create function public.goods_proof_invoice(p_workspace_id uuid, p_invoice_id uuid) returns public.invoices
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_invoice public.invoices;
begin
  select * into v_invoice from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id;
  if v_invoice.id is null then raise exception 'unknown invoice' using errcode = 'DKB02'; end if;
  return v_invoice;
end
$fn$;
revoke execute on function public.goods_proof_invoice(uuid, uuid) from public, anon, authenticated;

-- The proofs of the invoice [p_invoice_id], for who issues invoices or sees the finances.
create function public.invoice_goods_proofs_v1(p_workspace_id uuid, p_invoice_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'viewFinances') then 'viewFinances' else 'issueInvoices' end,
    p_refusal => 'you may not read the proofs of this invoice');
  return public.goods_proofs_told(public.goods_proof_invoice(p_workspace_id, p_invoice_id));
end
$fn$;
revoke execute on function public.invoice_goods_proofs_v1(uuid, uuid) from public, anon;
grant execute on function public.invoice_goods_proofs_v1(uuid, uuid) to authenticated;

-- Records a paper for the goods the invoice [p_invoice_id] sent to [p_to] (null while there is one country only). The same paper
-- sent twice is kept once. The invoice stays as it was issued. Answers like invoice_goods_proofs_v1.
create function public.record_goods_proof_v1(p_workspace_id uuid, p_invoice_id uuid, p_to text, p_kind text, p_issuer text, p_reference text,
  p_paper_on date, p_note text) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_actor uuid := public.command_actor(p_workspace_id, 'issueInvoices', p_refusal => 'you may not record the proofs of an invoice');
  v_invoice public.invoices := public.goods_proof_invoice(p_workspace_id, p_invoice_id);
  v_ways jsonb := public.goods_proof_ways(v_invoice);
  v_way jsonb;
  v_issuer text := btrim(coalesce(p_issuer, ''));
  v_reference text := btrim(coalesce(p_reference, ''));
  v_note text := btrim(coalesce(p_note, ''));
  v_problem text;
begin
  perform public.require_feature(p_workspace_id, 'invoicing');
  if not public.goods_proofs_asked(v_invoice) then
    raise exception 'a cancelled or fully credited invoice takes no proof' using errcode = 'DKQ25', detail = 'closed';
  end if;
  select w into v_way from jsonb_array_elements(v_ways) w
   where w ->> 'to' = p_to or (p_to is null and jsonb_array_length(v_ways) = 1);
  v_problem := case
    when v_way is null then 'way'
    when p_kind is null or not v_way -> 'kinds' ? p_kind then 'kind'
    when char_length(v_issuer) not between 2 and 200 then 'issuer'
    -- a letter of the customer has no number
    when char_length(v_reference) > 100 or (v_reference = '' and p_kind not in ('customer_statement', 'arrival_confirmation')) then 'reference'
    when p_paper_on is null or p_paper_on > public.workspace_today(p_workspace_id) then 'day'
    when char_length(v_note) > 500 then 'note' end;
  if v_problem is not null then
    raise exception 'this paper cannot be recorded: %', v_problem using errcode = 'DKQ25', detail = v_problem;
  end if;
  -- two sends of one paper follow each other
  perform pg_advisory_xact_lock(hashtextextended('goods_proof:' || p_invoice_id::text, 0));
  insert into public.goods_proof_records (workspace_id, invoice_id, country_to, kind, issuer, reference, paper_on, note, recorded_by_member_id, recorded_on)
  select p_workspace_id, p_invoice_id, v_way ->> 'to', p_kind, v_issuer, v_reference, p_paper_on, v_note, v_actor, public.workspace_today(p_workspace_id)
   where not exists (select 1 from public.goods_proof_records r
                      where r.invoice_id = p_invoice_id and r.withdrawn_on is null and r.country_to = v_way ->> 'to' and r.kind = p_kind
                        and r.issuer = v_issuer and r.reference = v_reference and r.paper_on = p_paper_on and r.note = v_note);
  return public.goods_proofs_told(v_invoice);
end
$fn$;
revoke execute on function public.record_goods_proof_v1(uuid, uuid, text, text, text, text, date, text) from public, anon;
grant execute on function public.record_goods_proof_v1(uuid, uuid, text, text, text, text, date, text) to authenticated;

-- Withdraws the recorded paper [p_proof_id] because of [p_reason]; it stays readable and counts no more. One that is withdrawn
-- already keeps its first reason. Answers like invoice_goods_proofs_v1.
create function public.withdraw_goods_proof_v1(p_workspace_id uuid, p_proof_id uuid, p_reason text) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_actor uuid := public.command_actor(p_workspace_id, 'issueInvoices', p_refusal => 'you may not withdraw the proofs of an invoice');
  v_reason text := btrim(coalesce(p_reason, ''));
  v_invoice uuid;
begin
  perform public.require_feature(p_workspace_id, 'invoicing');
  if char_length(v_reason) not between 3 and 500 then
    raise exception 'say in a few words why the paper does not count' using errcode = 'DKQ25', detail = 'reason';
  end if;
  update public.goods_proof_records r set withdrawn_by_member_id = v_actor, withdrawn_on = public.workspace_today(p_workspace_id), withdrawn_reason = v_reason
   where r.id = p_proof_id and r.workspace_id = p_workspace_id and r.withdrawn_on is null;
  select r.invoice_id into v_invoice from public.goods_proof_records r where r.id = p_proof_id and r.workspace_id = p_workspace_id;
  if v_invoice is null then raise exception 'this paper is not recorded' using errcode = 'DKQ25', detail = 'unknown'; end if;
  return public.goods_proofs_told(public.goods_proof_invoice(p_workspace_id, v_invoice));
end
$fn$;
revoke execute on function public.withdraw_goods_proof_v1(uuid, uuid, text) from public, anon;
grant execute on function public.withdraw_goods_proof_v1(uuid, uuid, text) to authenticated;

-- The invoices of the business whose proofs lack something, the earliest day first: what "What needs you" counts and the invoicing
-- page lists. For who issues invoices or sees the finances.
create function public.goods_proofs_missing_v1(p_workspace_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'viewFinances') then 'viewFinances' else 'issueInvoices' end,
    p_refusal => 'you may not read the proofs of invoices');
  return (
    select coalesce(jsonb_agg(jsonb_build_object('invoice_id', i.id, 'number', i.number, 'customer', i.member_name, 'day', w.day, 'due', w.due)
                              order by w.day, i.number collate "C"), '[]'::jsonb)
      from public.invoices i
      cross join lateral (select x ->> 'day' as day, (x ->> 'due')::boolean as due from jsonb_array_elements(public.goods_proof_ways(i)) x
                           where jsonb_array_length(x -> 'missing') > 0 order by x ->> 'day', x ->> 'due' desc limit 1) w
     where i.workspace_id = p_workspace_id and i.lines @> '[{"commercial": {"tax_facts": {"free_of_vat": {}}}}]'::jsonb
       and public.goods_proofs_asked(i));
end
$fn$;
revoke execute on function public.goods_proofs_missing_v1(uuid) from public, anon;
grant execute on function public.goods_proofs_missing_v1(uuid) to authenticated;

-- one figure more in the one read of "What needs you"
select pg_temp.patch('public.workspace_waiting_v1(uuid,text[])', array[array[
  $o$        (16, 'placeOffers', '{sessions}', '{makeReservations}')) s($o$,
  $n$        (16, 'placeOffers', '{sessions}', '{makeReservations}'),
        (17, 'goodsProofs', '{invoicing}', '{issueInvoices}')) s($n$], array[
  $o$        when 'placeOffers' then$o$,
  $n$        when 'goodsProofs' then
          v_said := jsonb_build_object('count', jsonb_array_length(public.goods_proofs_missing_v1(p_workspace_id)));
        when 'placeOffers' then$n$]]);

select public.set_deskilo_schema_version(1487);
