-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (two new columns on the periods; the journal answers a kind of blocker more, documents_without_issuer, which an app
--  of the last release reads as one it does not know: it refuses the file and names the document.)
--
-- Every document has an issuer, and the journal of a period leaves none out in silence.
--
--   * Every business has a default site: the site that stands for the business itself, with its name and country. A
--     business and its twin are born with one; a business of before gets one here. It needs no feature and no page.
--   * The journal counts days in the business's time zone. An invoice of 1 January 00:30 in Paris is the new year's,
--     and no longer the old year's because it was still 31 December in UTC.
--   * A document nobody issues is counted and named in the answer instead of missing from it.
--   * A period closed before this file keeps its content when it is exported again: its documents keep their UTC day,
--     and those it never held because the business had no default site stay out of it, named.
--
--   * An import of a configuration maps the file's default site to the business's own: two of them are refused by the
--     table, and a second one would take documents over.
--
-- The five functions written again here refuse with a code the app reads; compute_postings refused with 42501 before,
-- which an app of the last release reads the same way.
--
-- No issued document is written again: one that names no site is read as the default site's, as before.

-- ── what a closed period remembers ─────────────────────────────────────────────────────────────────────────────────
-- Inside the condition, so that running this again never marks a period that was closed since.
do $do$
begin
  if not exists (select 1 from information_schema.columns c
                  where c.table_schema = 'public' and c.table_name = 'book_periods' and c.column_name = 'days_in_utc') then
    -- audience: all row readers (how the days of a closed period were counted is as readable as the period)
    alter table public.book_periods
      add column days_in_utc boolean not null default false,
      add column issuer_missing boolean not null default false;
    -- The stamp of the system columns rests meanwhile: nobody changed these periods.
    alter table public.book_periods disable trigger zz_system_columns_stamp;
    update public.book_periods p
       set days_in_utc = true,
           -- Only where a file was handed out: a closed period nobody exported has no content to keep, and its journal
           -- is complete from its first export on.
           issuer_missing =
             exists (select 1 from public.sites s where s.workspace_id = p.workspace_id)
             and not exists (select 1 from public.sites s where s.workspace_id = p.workspace_id and s.is_default)
             and exists (select 1 from public.book_exports e
                          where e.workspace_id = p.workspace_id
                            and e.period_from <= p.period_to and e.period_to >= p.period_from)
     where p.reopened_at is null;
    alter table public.book_periods enable trigger zz_system_columns_stamp;
  end if;
end;
$do$;
comment on column public.book_periods.days_in_utc is
  'Closed while the journal still counted days in UTC: its documents keep their UTC day, so a second export equals the first.';
comment on column public.book_periods.issuer_missing is
  'Closed and exported while the business had sites but no default one: documents without a site stay out until it is reopened, and are named.';

-- ── the site that stands for the business itself ───────────────────────────────────────────────────────────────────
-- Gives a business its default site and answers that site's id; a business that has one keeps it, so it may be asked
-- any number of times. The oldest site in the business's own country and under its own numbers becomes it, and hands its
-- address and its numbers to the business where the business has none. A business without such a site gets a new one
-- with its name and country.
create or replace function public.ensure_default_site(p_workspace_id uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_ws public.workspaces;
  v_site public.sites;
  v_country text;
begin
  select * into v_site from public.sites s where s.workspace_id = p_workspace_id and s.is_default;
  if v_site.id is not null then return v_site.id; end if;
  -- Of two calls at once the second waits here and then finds the first one's site. Not "for update": both may have
  -- written a site already, whose reference to the business such a lock would wait for.
  select * into v_ws from public.workspaces w where w.id = p_workspace_id for no key update;
  select * into v_site from public.sites s where s.workspace_id = p_workspace_id and s.is_default;
  if v_ws.id is null or v_site.id is not null then return v_site.id; end if;
  -- A country no list knows was accepted once and is refused on a new row: the site's stays empty then.
  v_country := case when public.country_known(v_ws.country_code, 'postal') then v_ws.country_code else '' end;

  -- Documents of the default site carry the business's country, so a site abroad cannot become it: its documents would
  -- change their country and their tax with it. Nor can one whose own numbers are not the business's: its documents
  -- would name another company from here on.
  select * into v_site from public.sites s
   where s.workspace_id = p_workspace_id
     and (btrim(s.country_code) = '' or upper(btrim(s.country_code)) = v_ws.country_code)
     and (btrim(coalesce(v_ws.legal_id, '')) = ''
          or replace(s.legal_id, ' ', '') in ('', replace(v_ws.legal_id, ' ', '')))
     and (btrim(coalesce(v_ws.vat_id, '')) = ''
          or upper(replace(s.vat_id, ' ', '')) in ('', upper(replace(v_ws.vat_id, ' ', ''))))
   order by s.created_at, s.sort_order, s.id limit 1;
  if v_site.id is null then
    insert into public.sites (workspace_id, name, country_code, is_default)
    values (p_workspace_id, btrim(left(coalesce(nullif(btrim(v_ws.name), ''), 'Site'), 80)), v_country, true)
    returning * into v_site;
    return v_site.id;
  end if;

  update public.sites s
     set is_default = true,
         country_code = case when btrim(s.country_code) = '' then v_country else s.country_code end
   where s.id = v_site.id;
  -- An address goes over whole or not at all, never one line of it beside another address. A site's fields are longer
  -- than the business's: what does not fit stays on the site only, because a cut address is a wrong one.
  update public.workspaces w
     set street = v_site.street, postal_code = v_site.postal_code, city = v_site.city
   where w.id = p_workspace_id
     and btrim(concat(w.street, w.postal_code, w.city, w.address)) = ''
     and btrim(concat(v_site.street, v_site.city)) <> ''
     and char_length(v_site.street) <= 120 and char_length(v_site.postal_code) <= 12 and char_length(v_site.city) <= 60;
  -- The documents of the site's members showed its numbers until now and show the business's from here on.
  update public.workspaces w
     set legal_id = case when btrim(coalesce(w.legal_id, '')) = '' and char_length(v_site.legal_id) <= 30
                         then v_site.legal_id else w.legal_id end,
         vat_id = case when btrim(coalesce(w.vat_id, '')) = '' and char_length(v_site.vat_id) <= 20
                       then v_site.vat_id else w.vat_id end,
         tax_exemption_reason = case when btrim(coalesce(w.tax_exemption_reason, '')) = ''
                                      and char_length(v_site.tax_exemption_reason) <= 120
                                     then v_site.tax_exemption_reason else w.tax_exemption_reason end
   where w.id = p_workspace_id
     and btrim(concat(v_site.legal_id, v_site.vat_id, v_site.tax_exemption_reason)) <> '';
  return v_site.id;
end;
$fn$;
revoke execute on function public.ensure_default_site(uuid) from public, anon, authenticated;

-- ── the day of a posting ───────────────────────────────────────────────────────────────────────────────────────────
-- The day a moment counts on in the journal: the day in the business's time zone p_tz. A moment whose day, counted
-- either way, lies in a period closed under the former count (p_utc_days) keeps its UTC day: what that period held
-- stays in it, and nothing new moves into it.
create or replace function public.posting_day(p_at timestamptz, p_tz text, p_utc_days datemultirange)
returns date language sql stable set search_path = public as $fn$
  select case when d.utc <@ p_utc_days or d.local <@ p_utc_days then d.utc else d.local end
    from (select (p_at at time zone 'UTC')::date as utc, (p_at at time zone p_tz)::date as local) d;
$fn$;
revoke execute on function public.posting_day(timestamptz, text, datemultirange) from public, anon, authenticated;

-- ── born with it ───────────────────────────────────────────────────────────────────────────────────────────────────
-- Creates a business for the person signed in, with its test twin when asked, and gives each its default site.
-- restates 0202
CREATE OR REPLACE FUNCTION public.create_workspace(p_name text, p_country_code text, p_currency_code text, p_timezone text, p_environment text DEFAULT 'dev'::text, p_with_twin boolean DEFAULT true, p_feature_flags jsonb DEFAULT NULL::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ws_id uuid;
  twin_id uuid;
  v_pair uuid;
  v_other text;
  -- Only an object is accepted. A client that sends an array or a
  -- string does not get to decide the shape of this column.
  v_flags jsonb := case
    when p_feature_flags is null then '{}'::jsonb
    when jsonb_typeof(p_feature_flags) = 'object' then p_feature_flags
    else '{}'::jsonb
  end;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  if not public.user_has_email(auth.uid()) then raise exception 'an owner must have an e-mail address' using errcode = 'DKN02', detail = 'owner_email'; end if;
  if coalesce(p_environment, 'dev') not in ('dev', 'prod') then
    raise exception 'unknown environment %', p_environment using errcode = 'DKN02', detail = 'environment';
  end if;
  v_pair := case when p_with_twin then gen_random_uuid() else null end;
  insert into public.workspaces
    (name, country_code, currency_code, timezone, created_by, environment,
     pair_id, feature_flags)
  values (p_name, upper(p_country_code), upper(p_currency_code), p_timezone,
          auth.uid(), coalesce(p_environment, 'dev'), v_pair, v_flags)
  returning id into ws_id;
  -- #5287: a currency withdrawn on or before the new workspace's own day is refused; the creation rolls back.
  perform public.refuse('DKR04', jsonb_build_object('currency', c.code, 'withdrawn_on', c.withdrawn_on),
      format('the currency %s was withdrawn on %s', c.code, c.withdrawn_on))
     from public.currency_reference c
    where c.code = upper(p_currency_code)
      and c.withdrawn_on <= public.workspace_today(ws_id);
  insert into public.members (workspace_id, user_id, is_admin, is_owner, origin)
  values (ws_id, auth.uid(), true, true, 'founder');
  update public.members set member_number = public.next_document_number(ws_id, 'member')
    where workspace_id = ws_id and user_id = auth.uid();
  -- the site that stands for the business itself: its first document already has an issuer
  perform public.ensure_default_site(ws_id);
  if p_with_twin then
    v_other := case when coalesce(p_environment, 'dev') = 'dev' then 'prod' else 'dev' end;
    insert into public.workspaces
      (name, country_code, currency_code, timezone, created_by, environment,
       pair_id, feature_flags)
    values (p_name, upper(p_country_code), upper(p_currency_code), p_timezone,
            auth.uid(), v_other, v_pair, v_flags)
    returning id into twin_id;
    insert into public.members (workspace_id, user_id, is_admin, is_owner, origin)
    values (twin_id, auth.uid(), true, true, 'founder');
    update public.members set member_number = public.next_document_number(twin_id, 'member')
      where workspace_id = twin_id and user_id = auth.uid();
    perform public.ensure_default_site(twin_id);
  end if;
  return ws_id;
end;
$function$;
revoke execute on function public.create_workspace(text, text, text, text, text, boolean, jsonb) from public, anon;

-- Creates the missing twin of a business from its configuration; the twin has a default site even when the business it
-- copies had none.
-- restates 0185
CREATE OR REPLACE FUNCTION public.create_workspace_twin(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  twin_id uuid;
  v_pair uuid;
begin
  if not public.is_owner_of(p_workspace_id) then
    raise exception 'only owners may create the twin' using errcode = 'DKN01';
  end if;
  select * into v_ws from public.workspaces where id = p_workspace_id;
  if public.workspace_twin_id(p_workspace_id) is not null then
    raise exception 'this workspace already has its twin' using errcode = 'DKN02', detail = 'twin_exists';
  end if;
  v_pair := coalesce(v_ws.pair_id, gen_random_uuid());
  update public.workspaces set pair_id = v_pair where id = p_workspace_id;
  insert into public.workspaces
    (name, country_code, currency_code, timezone, created_by, environment, pair_id)
  values (v_ws.name, v_ws.country_code, v_ws.currency_code, v_ws.timezone,
          auth.uid(), case when v_ws.environment = 'dev' then 'prod' else 'dev' end, v_pair)
  returning id into twin_id;
  insert into public.members (workspace_id, user_id, is_admin, is_owner, origin)
  values (twin_id, auth.uid(), true, true, 'founder');
  update public.members set member_number = public.next_document_number(twin_id, 'member')
    where workspace_id = twin_id and user_id = auth.uid();
  perform public.import_workspace_configuration(twin_id, public.export_workspace_configuration(p_workspace_id), 'mirror');
  -- after the copy, so that a default site it brought along is the one that stays
  perform public.ensure_default_site(twin_id);
  return twin_id;
end;
$function$;
revoke execute on function public.create_workspace_twin(uuid) from public, anon;

-- Writes a site of a business; the first one a business gets becomes its default site.
-- restates 0789
CREATE OR REPLACE FUNCTION public.upsert_site(p_workspace_id uuid, p_id uuid, p_name text, p_street text, p_postal_code text, p_city text, p_country_code text, p_legal_id text, p_sort_order integer DEFAULT 0, p_vat_id text DEFAULT ''::text, p_tax_exemption_reason text DEFAULT ''::text, p_subdivision text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_id uuid;
begin
  if not public.has_permission(p_workspace_id, 'manageSites') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  if p_id is null then
    insert into public.sites (workspace_id, name, street, postal_code, city, country_code, legal_id, sort_order, vat_id, tax_exemption_reason, subdivision)
    values (p_workspace_id, btrim(p_name), btrim(coalesce(p_street,'')), btrim(coalesce(p_postal_code,'')), btrim(coalesce(p_city,'')),
            upper(btrim(coalesce(p_country_code,''))), btrim(coalesce(p_legal_id,'')), coalesce(p_sort_order, 0),
            btrim(coalesce(p_vat_id,'')), btrim(coalesce(p_tax_exemption_reason,'')),
            public.subdivision_code(p_subdivision))
    returning id into v_id;
  else
    update public.sites
       set name = btrim(p_name), street = btrim(coalesce(p_street,'')), postal_code = btrim(coalesce(p_postal_code,'')),
           city = btrim(coalesce(p_city,'')), country_code = upper(btrim(coalesce(p_country_code,''))),
           legal_id = btrim(coalesce(p_legal_id,'')), sort_order = coalesce(p_sort_order, sort_order),
           vat_id = btrim(coalesce(p_vat_id,'')), tax_exemption_reason = btrim(coalesce(p_tax_exemption_reason,'')),
           subdivision = case when p_subdivision is null then subdivision else public.subdivision_code(p_subdivision) end
     where id = p_id and workspace_id = p_workspace_id
    returning id into v_id;
    if v_id is null then raise exception 'unknown site' using errcode = 'DKN04', detail = 'site_unknown'; end if;
  end if;
  -- the first site of a business becomes the one that stands for the business itself
  perform public.ensure_default_site(p_workspace_id);
  return v_id;
end;
$function$;
revoke execute on function public.upsert_site(uuid, uuid, text, text, text, text, text, text, integer, text, text, text)
  from public, anon;

-- ── the journal ────────────────────────────────────────────────────────────────────────────────────────────────────
-- Computes the balanced entries of an issuer for a period and names what blocks them. Days are the business's own
-- (posting_day), and a document no issuer answers for is named with the first one's number and how many there are.
-- restates 0590: 52 of 440 lines change
CREATE OR REPLACE FUNCTION public.compute_postings(p_workspace_id uuid, p_issuer_site_id uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_postings jsonb := '[]'::jsonb;
  v_blockers jsonb := '{}'::jsonb;
  i record;
  m record;
  t record;
  v_lines jsonb;
  v_gross bigint;
  v_paid bigint;
  v_spent bigint;
  v_day date;
  v_rest bigint;
  v_left bigint;
  v_part bigint;
  v_tax bigint;
  v_n int;
  v_k int;
  d record;
  pl record;
  pay record;
  v_sign int;
  v_net bigint;
  v_rec bigint;
  v_grp text;
  v_default boolean;
  v_unqualified boolean;
  v_tz text;
  v_points jsonb;
  v_deferred uuid[];
  v_vat_role text;
  rel record;
  v_space text;
  v_converted jsonb;
  v_entry record;
  v_fx public.document_exchange_rates;
  -- the days of the periods closed while the books counted in UTC
  v_utc_days datemultirange;
  -- the days on which documents without a site have no issuer
  v_unissued datemultirange := '{}';
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = 'DKN01'; end if;
  if not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'you may not read the books' using errcode = 'DKN01';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'a period runs from a day to a later one' using errcode = 'DKN02', detail = 'period';
  end if;
  select s.country_code, s.is_default into v_country, v_default from public.sites s
   where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id;
  if not found then raise exception 'unknown issuer' using errcode = 'DKA03', detail = 'issuer_unknown'; end if;

  -- A document that names no site is the default site's. It has no issuer
  -- where the business has no default site, and in a period that was closed
  -- and exported while it had none. Such documents are computed as if this
  -- issuer answered for them, then taken out again and named (below), so
  -- the rules that find them are written once.
  if v_default then
    select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_unissued
      from public.book_periods bp
     where bp.workspace_id = p_workspace_id and bp.issuer_missing and bp.reopened_at is null;
  elsif (public.default_site(p_workspace_id)).id is null then
    v_default := true;
    v_unissued := '{(,)}';
  end if;

  -- ── the tax points (0521) ─────────────────────────────────────────────
  -- The declaration's own engine (`vat_return_amounts`, 0402) dates the
  -- output tax of every invoice. Tax not exactly due on the invoice day
  -- waits on `vat_pending` and is released to `vat_output:<group>` on each
  -- tax point, as the FEC does it (`fec_writer.dart`).
  select coalesce(nullif(w.timezone, ''), 'UTC'), w.currency_code into v_tz, v_space
    from public.workspaces w where w.id = p_workspace_id;
  -- Reopened periods count too: their documents may not slip into a period
  -- closed since then.
  select coalesce(range_agg(daterange(bp.period_from, bp.period_to, '[]')), '{}') into v_utc_days
    from public.book_periods bp where bp.workspace_id = p_workspace_id and bp.days_in_utc;
  select coalesce(jsonb_agg(jsonb_build_object('id', a.invoice_id, 'on', a.tax_point, 'percent', a.percent,
                                               'category', a.category, 'vat', a.gross_cents - a.net_cents)), '[]'::jsonb)
    into v_points
    from public.vat_return_amounts(p_workspace_id, '1900-01-01', '9999-12-31') a;
  with pts as (
    select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, (e ->> 'vat')::bigint as vat
      from jsonb_array_elements(v_points) e
  ), docs as (
    select inv.id, (inv.issued_at at time zone v_tz)::date as issued,
           coalesce((select sum((e ->> 'vat_cents')::bigint)
                       from jsonb_array_elements(coalesce(inv.vat_totals, '[]'::jsonb)) e), 0) as vat
      from public.invoices inv
     where inv.workspace_id = p_workspace_id
       and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
       and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
  )
  select coalesce(array_agg(docs.id), '{}') into v_deferred
    from docs
   where docs.vat <> 0
     and (exists (select 1 from pts where pts.id = docs.id and pts.vat <> 0 and pts.d <> docs.issued)
          or coalesce((select sum(pts.vat) from pts where pts.id = docs.id and pts.d = docs.issued), 0) <> docs.vat);

  -- ── the documents of the period ───────────────────────────────────────
  for i in
    select inv.* from public.invoices inv
     where inv.workspace_id = p_workspace_id
       and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
       and inv.voided_at is null
       and coalesce(inv.kind, '') <> 'settlement'
       and public.posting_day(inv.issued_at, v_tz, v_utc_days) between p_from and p_to
     order by inv.issued_at, inv.number
  loop
    v_day := public.posting_day(i.issued_at, v_tz, v_utc_days);
    v_gross := coalesce((select sum((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint)
                           from jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) e), i.total_cents);
    if jsonb_array_length(coalesce(i.vat_totals, '[]'::jsonb)) = 0 then v_gross := i.total_cents; end if;
    select coalesce(sum(-(l ->> 'amount_cents')::bigint) filter (where l ->> 'kind' = 'payment'), 0),
           coalesce(sum(-(l ->> 'amount_cents')::bigint) filter (where l ->> 'kind' = 'expense'), 0)
      into v_paid, v_spent
      from jsonb_array_elements(coalesce(i.lines, '[]'::jsonb)) l
     where coalesce((l ->> 'vat_percent')::numeric, 0) = 0 and (l ->> 'amount_cents')::bigint < 0;
    if v_gross - v_paid - v_spent <> i.total_cents then
      v_blockers := v_blockers || jsonb_build_object('unbalanced:' || i.number,
        jsonb_build_object('block', 'unbalanced', 'subject', i.number));
      continue;
    end if;
    v_lines := public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_gross, true);
    for t in
      select (e ->> 'net_cents')::bigint as net, (e ->> 'vat_cents')::bigint as vat,
             nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                              coalesce(e ->> 'category', 'S'), v_day), '') as grp
        from jsonb_array_elements(coalesce(i.vat_totals, '[]'::jsonb)) with ordinality x(e, n)
       order by n
    loop
      v_lines := v_lines || public.posting_line(p_issuer_site_id, 'revenue', t.grp, v_day, t.net, false);
      if t.vat <> 0 then
        v_vat_role := case when i.id = any(v_deferred) then 'vat_pending' else 'vat_output' end;
        v_lines := v_lines || public.posting_line(p_issuer_site_id, v_vat_role,
          case when v_vat_role = 'vat_pending' then null else t.grp end, v_day, t.vat, false);
      end if;
    end loop;
    if jsonb_array_length(coalesce(i.vat_totals, '[]'::jsonb)) = 0 then
      v_lines := v_lines || public.posting_line(p_issuer_site_id, 'revenue', null, v_day, i.total_cents, false);
    end if;
    v_postings := v_postings || public.posting_entry('sales',
      case when i.total_cents < 0 then 'credit_note' else 'invoice' end, v_day, i.id, i.number, i.currency, v_lines);
    if v_paid <> 0 then
      v_postings := v_postings || public.posting_entry('bank', 'receipt', v_day, i.id, i.number, i.currency,
        public.posting_line(p_issuer_site_id, 'bank', null, v_day, v_paid, true)
        || public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_paid, false));
    end if;
    -- A netted expense credit (v_spent) books nothing here (0524): the
    -- member's receipt booked the expense against the member's account
    -- when it was approved, and the netting only settles that account.
  end loop;

  -- ── receipts and write-offs dated in the period ───────────────────────
  -- A settlement's payment is allocated to its sources, oldest first and to
  -- the cent (accounting_view.dart); the settlement itself books nothing.
  for m in
    with own as (
      -- A refunded credit note's match holds the amount paid OUT, positive
      -- (0436): it is money leaving the bank, signed as such.
      select inv.id, inv.number, inv.currency, inv.total_cents, inv.vat_totals,
             (case when x.resolution = 'refunded' and inv.total_cents < 0 and x.paid_cents > 0
                   then -x.paid_cents else x.paid_cents end)::bigint as paid,
             x.matched_at, x.writeoff_at,
             public.provider_receipt_split(inv.id, x.payment_ledger_id, x.paid_cents) as clearing
        from public.invoices inv
        join public.invoice_matches x on x.invoice_id = inv.id and x.status = 'confirmed'
       where inv.workspace_id = p_workspace_id
         and (inv.site_id = p_issuer_site_id or (inv.site_id is null and v_default))
         and inv.voided_at is null and coalesce(inv.kind, '') <> 'settlement'
    ), alloc as (
      select src.id, src.number, src.currency, src.total_cents, src.vat_totals,
             greatest(least(src.total_cents::bigint,
                            x.paid_cents - coalesce(sum(s.total) over (
                              partition by st.id order by s.n rows between unbounded preceding and 1 preceding), 0)),
                      0)::bigint as paid,
             x.matched_at, x.writeoff_at, '[]'::jsonb as clearing
        from public.invoices st
        join public.invoice_matches x on x.invoice_id = st.id and x.status = 'confirmed'
        cross join lateral (
          select (e ->> 'invoice_id')::uuid as invoice_id, (e ->> 'total_cents')::bigint as total, n
            from jsonb_array_elements(coalesce(st.settles, '[]'::jsonb)) with ordinality y(e, n)) s
        join public.invoices src on src.id = s.invoice_id
       where st.workspace_id = p_workspace_id and st.kind = 'settlement' and st.voided_at is null
    )
    select * from own union all select * from alloc where paid > 0
  loop
    v_day := public.posting_day(m.matched_at, v_tz, v_utc_days);
    if v_day between p_from and p_to and m.paid <> 0 then
      v_postings := v_postings || public.posting_bank_entry(p_workspace_id, m.id, public.posting_entry('bank',
        case when m.paid < 0 then 'refund' else 'receipt' end, v_day, m.id, m.number, m.currency,
        public.provider_clearing_lines(p_issuer_site_id, v_day, m.paid, m.clearing)
        || public.posting_line(p_issuer_site_id, 'customers', null, v_day, m.paid, false)));
    end if;
    v_rest := m.total_cents - m.paid;
    v_day := public.posting_day(m.writeoff_at, v_tz, v_utc_days);
    if v_day between p_from and p_to and v_rest > 0 then
      v_lines := '[]'::jsonb;
      v_n := greatest(jsonb_array_length(coalesce(m.vat_totals, '[]'::jsonb)), 1);
      v_gross := coalesce((select sum((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint)
                             from jsonb_array_elements(coalesce(m.vat_totals, '[]'::jsonb)) e), 0);
      v_left := v_rest;
      v_k := 0;
      for t in
        select ((e ->> 'net_cents')::bigint + (e ->> 'vat_cents')::bigint) as gross,
               (e ->> 'vat_cents')::bigint as vat,
               nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                                coalesce(e ->> 'category', 'S'), v_day), '') as grp
          from jsonb_array_elements(coalesce(m.vat_totals, '[]'::jsonb)) with ordinality x(e, n)
         order by n
      loop
        v_k := v_k + 1;
        v_part := case when v_k = v_n or v_gross = 0 then v_left else (v_rest * t.gross) / v_gross end;
        v_left := v_left - v_part;
        v_tax := case when t.gross = 0 then 0 else (v_part * t.vat) / t.gross end;
        -- A deferred invoice's unpaid tax never left vat_pending (0526).
        v_lines := v_lines
          || public.posting_line(p_issuer_site_id, 'write_off', null, v_day, v_part - v_tax, true)
          || case when m.id = any(v_deferred)
                  then public.posting_line(p_issuer_site_id, 'vat_pending', null, v_day, v_tax, true)
                  else public.posting_line(p_issuer_site_id, 'vat_output', t.grp, v_day, v_tax, true) end;
      end loop;
      if v_k = 0 then
        v_lines := public.posting_line(p_issuer_site_id, 'write_off', null, v_day, v_rest, true);
      end if;
      v_lines := v_lines || public.posting_line(p_issuer_site_id, 'customers', null, v_day, v_rest, false);
      v_postings := v_postings || public.posting_entry('other', 'write_off', v_day, m.id, m.number, m.currency, v_lines);
    end if;
  end loop;

  -- ── a provider's fee and payout through its clearing account (0698) ──
  if v_default then
    v_postings := v_postings
      || public.provider_settlement_postings(p_workspace_id, p_issuer_site_id, p_from, p_to, v_country, v_tz, v_space);
  end if;

  -- ── the output tax released on its tax points (0521) ──────────────────
  for rel in
    select (e ->> 'id')::uuid as id, (e ->> 'on')::date as d, inv.number, inv.currency,
           nullif(public.posting_rate_group(v_country, (e ->> 'percent')::numeric,
                                            coalesce(e ->> 'category', 'S'), (e ->> 'on')::date), '') as grp,
           sum((e ->> 'vat')::bigint)::bigint as vat
      from jsonb_array_elements(v_points) e
      join public.invoices inv on inv.id = (e ->> 'id')::uuid
     where (e ->> 'id')::uuid = any(v_deferred)
       and (e ->> 'on')::date between p_from and p_to
     group by 1, 2, 3, 4, 5
    having sum((e ->> 'vat')::bigint) <> 0
     order by 2, 3, 5
  loop
    v_postings := v_postings || public.posting_entry('other', 'vat_release', rel.d, rel.id, rel.number, rel.currency,
      public.posting_line(p_issuer_site_id, 'vat_pending', null, rel.d, rel.vat, true)
      || public.posting_line(p_issuer_site_id, 'vat_output', rel.grp, rel.d, rel.vat, false));
  end loop;

  -- ── purchases and the money paid on them (0519, 0524) ─────────────────
  -- A purchase document names no issuer: the workspace's default issuer
  -- books it. A supplier's bill is owed to `suppliers`; a member's receipt
  -- is credited to the member's account (`customers`), which an invoice
  -- later nets or a reimbursement pays.
  if v_default then
    for d in
      select pd.* from public.purchase_documents pd
       where pd.workspace_id = p_workspace_id and pd.state = 'approved'
         and (pd.kind = 'member_receipt'
              or (pd.kind in ('bill', 'credit_note')
                  and exists (select 1 from public.purchase_obligations o
                               where o.purchase_id = pd.id and o.creditor_kind = 'supplier')))
         and coalesce(pd.original_date, pd.received_on) between p_from and p_to
       order by coalesce(pd.original_date, pd.received_on), pd.original_reference
    loop
      v_day := coalesce(d.original_date, d.received_on);
      v_sign := case when d.kind = 'credit_note' then -1 else 1 end;
      v_lines := '[]'::jsonb;
      v_gross := 0;
      -- A taxed line whose deductible share is not qualified yet is never
      -- guessed: the bill waits, named.
      v_unqualified := exists (select 1 from public.purchase_lines q
                                where q.purchase_id = d.id and coalesce(q.tax_cents, 0) <> 0
                                  and q.recoverable_tax_cents is null);
      if v_unqualified then
        v_blockers := v_blockers || jsonb_build_object('unclassifiedTax:' || d.original_reference,
          jsonb_build_object('block', 'unclassifiedTax', 'subject', d.original_reference));
        continue;
      end if;
      for pl in select * from public.purchase_lines where purchase_id = d.id order by line_no loop
        v_tax := coalesce(pl.tax_cents, 0);
        v_rec := coalesce(pl.recoverable_tax_cents, 0);
        v_net := coalesce(pl.net_cents, pl.gross_cents - v_tax);
        v_gross := v_gross + pl.gross_cents;
        v_grp := case when pl.tax_rate_percent is null then null
                      else nullif(public.posting_rate_group(v_country, pl.tax_rate_percent, 'S', v_day), '') end;
        -- What the line is for decides its debit (0587): equipment, stock,
        -- a prepayment or a deposit is not an operating cost; an unmapped
        -- role blocks, named, instead of falling back to `expenses`.
        v_lines := v_lines || public.posting_line(p_issuer_site_id,
          case pl.recognition_kind
            when 'asset' then 'fixed_assets'
            when 'stock' then 'stock'
            when 'prepayment' then 'prepayments'
            when 'deposit' then 'deposits'
            else 'expenses' end, null, v_day,
                                                  v_sign * (v_net + v_tax - v_rec), true);
        if v_rec <> 0 then
          v_lines := v_lines || public.posting_line(p_issuer_site_id, 'vat_input', v_grp, v_day, v_sign * v_rec, true);
        end if;
      end loop;
      v_lines := v_lines || public.posting_line(p_issuer_site_id,
        case when d.kind = 'member_receipt' then 'customers' else 'suppliers' end,
        null, v_day, v_sign * v_gross, false);
      v_postings := v_postings || public.posting_entry('purchases',
        case when d.kind = 'member_receipt' then 'member_receipt'
             when v_sign < 0 then 'supplier_credit_note' else 'supplier_bill' end,
        v_day, d.id, d.original_reference, d.currency, v_lines);
    end loop;

    for pay in
      select a.amount_cents::bigint as amount, pd.id, pd.original_reference, pd.currency,
             coalesce(p.reported_paid_on, public.posting_day(a.created_datetime, v_tz, v_utc_days)) as paid_on,
             o.creditor_kind, a.payment_id
        from public.purchase_settlement_allocations a
        join public.purchase_obligations o on o.id = a.obligation_id
        join public.purchase_documents pd on pd.id = o.purchase_id
        left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
       where a.workspace_id = p_workspace_id and a.kind = 'payment'
         and pd.state = 'approved' and pd.kind in ('bill', 'credit_note', 'member_receipt')
         and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
       order by 5, a.created_datetime, a.id
    loop
      if pay.paid_on between p_from and p_to then
        v_postings := v_postings || jsonb_build_array((public.posting_entry('bank',
          case when pay.creditor_kind = 'member' then 'reimbursement' else 'supplier_payment' end,
          pay.paid_on, pay.id, pay.original_reference, pay.currency,
          public.posting_line(p_issuer_site_id,
            case when pay.creditor_kind = 'member' then 'customers' else 'suppliers' end,
            null, pay.paid_on, pay.amount, true)
          || public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, false)) -> 0)
          || public.bank_line_out_facts(p_workspace_id, pay.payment_id));
      end if;
    end loop;
  end if;

  -- ── the acquisition tax of a service bought abroad (0622) ────────────
  -- Dr vat_input (deductible) and Dr expenses (the rest) / Cr vat_output
  -- (the tax owed), on the expense's tax point (#3152).
  if v_default then
    for t in
      select a.expense_id, a.tax_point, a.percent,
             (sum(a.gross_cents - a.net_cents) filter (where a.category = 'acquisition'))::bigint as owed,
             coalesce(sum(a.gross_cents - a.net_cents) filter (where a.category in ('S', 'asset')), 0)::bigint as deductible
        from public.vat_input_amounts(p_workspace_id, p_from, p_to) a
       group by a.expense_id, a.tax_point, a.percent
      having count(*) filter (where a.category = 'acquisition') > 0
       order by a.tax_point, a.expense_id
    loop
      v_grp := public.posting_rate_group(v_country, t.percent, 'S', t.tax_point);
      v_postings := v_postings || public.posting_entry('purchases', 'acquisition_tax', t.tax_point,
        t.expense_id, left(t.expense_id::text, 8),
        (select ws.currency_code from public.workspaces ws where ws.id = p_workspace_id),
        public.posting_line(p_issuer_site_id, 'vat_input', v_grp, t.tax_point, t.deductible, true)
        || public.posting_line(p_issuer_site_id, 'expenses', null, t.tax_point, t.owed - t.deductible, true)
        || public.posting_line(p_issuer_site_id, 'vat_output', v_grp, t.tax_point, t.owed, false));
    end loop;
  end if;

  -- ── what no issuer answers for: taken out, counted and named ──────────
  if not isempty(v_unissued) then
    select coalesce(jsonb_agg(e.p order by e.n) filter (where not e.left_out), '[]'::jsonb),
           count(distinct e.p ->> 'document_id') filter (where e.left_out),
           (array_agg(coalesce(nullif(e.p ->> 'document_number', ''), e.p ->> 'document_id')
                      order by e.p ->> 'date', e.n) filter (where e.left_out))[1]
      into v_postings, v_n, v_grp
      from (select x.p, x.n,
                   (x.p ->> 'date')::date <@ v_unissued
                   and not exists (select 1 from public.invoices inv
                                    where inv.id = (x.p ->> 'document_id')::uuid
                                      and inv.site_id = p_issuer_site_id) as left_out
              from jsonb_array_elements(v_postings) with ordinality x(p, n)) e;
    if v_n > 0 then
      v_blockers := v_blockers || jsonb_build_object('documents_without_issuer',
        jsonb_build_object('block', 'documents_without_issuer', 'subject', v_grp, 'count', v_n));
    end if;
  end if;

  -- ── a purchase in another currency, at its recorded rate ──────────────
  -- A purchase document in another currency than the space's is booked,
  -- with its payments, in the space's currency at the rate recorded with it
  -- (`posting_at_rate`); each line keeps its original amount and the entry
  -- names its original currency and rate. Without a recorded rate the
  -- entry blocks, named `reference (currency)`. An invoice is issued in the
  -- space's currency and passes as it is.
  v_converted := '[]'::jsonb;
  for v_entry in select p from jsonb_array_elements(v_postings) p loop
    if v_entry.p ->> 'currency' = v_space
       or v_entry.p ->> 'kind' not in ('supplier_bill', 'supplier_credit_note', 'member_receipt',
                                 'supplier_payment', 'reimbursement') then
      v_converted := v_converted || jsonb_build_array(v_entry.p);
      continue;
    end if;
    select * into v_fx from public.document_exchange_rates x
     where x.workspace_id = p_workspace_id and x.document_kind = 'purchase'
       and x.document_id = (v_entry.p ->> 'document_id')::uuid
       and x.currency = v_entry.p ->> 'currency' and x.functional_currency = v_space;
    if v_fx.id is null then
      v_grp := coalesce(nullif(v_entry.p ->> 'document_number', ''), v_entry.p ->> 'document_id')
               || ' (' || (v_entry.p ->> 'currency') || ')';
      v_blockers := v_blockers || jsonb_build_object('missingRate:' || v_grp,
        jsonb_build_object('block', 'missingRate', 'subject', v_grp));
      continue;
    end if;
    v_converted := v_converted || jsonb_build_array(
      public.posting_at_rate(v_entry.p, v_space, v_fx.rate, v_fx.rate_date, v_fx.source));
  end loop;
  v_postings := v_converted;

  -- ── what blocks, each named once ──────────────────────────────────────
  select v_blockers || coalesce(jsonb_object_agg(b ->> 'block' || ':' || (b ->> 'subject'), b), '{}'::jsonb)
    into v_blockers
    from jsonb_array_elements(v_postings) p, jsonb_array_elements(p -> 'lines') l,
         lateral (select l -> 'blocked' as b) q
   where l ? 'blocked';

  return jsonb_build_object(
    'period', jsonb_build_object('from', p_from, 'to', p_to),
    'postings', coalesce((
      select jsonb_agg(jsonb_set(p, '{lines}', coalesce((
               select jsonb_agg(l order by n) from jsonb_array_elements(p -> 'lines') with ordinality z(l, n)
                where not l ? 'blocked'), '[]'::jsonb))
             order by (p ->> 'date'), array_position(array['sales', 'bank', 'purchases', 'other'], p ->> 'journal'),
                      (p ->> 'document_number'))
        from jsonb_array_elements(v_postings) p), '[]'::jsonb),
    'blockers', coalesce((select jsonb_agg(v order by k) from jsonb_each(v_blockers) e(k, v)), '[]'::jsonb));
end;
$function$;
revoke execute on function public.compute_postings(uuid, uuid, date, date) from public, anon;

-- ── a configuration copied from another business ───────────────────────────────────────────────────────────────────
-- Writes an exported configuration into a business: "mirror" makes it equal, "merge" adds to it. Neither moves the
-- default site.
-- restates 0177: 24 of 344 lines change
CREATE OR REPLACE FUNCTION public.import_workspace_configuration(p_workspace_id uuid, p_configuration jsonb, p_mode text DEFAULT 'mirror'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_fence jsonb; v_ws jsonb; v_t jsonb; v_row jsonb; v_id uuid; v_seq public.number_sequences;
begin
  if auth.uid() is null or not (public.has_permission(p_workspace_id, 'manageConfiguration') or public.has_permission(p_workspace_id, case (select environment from public.workspaces where id = p_workspace_id) when 'prod' then 'deployToProd' else 'deployToDev' end)) then
    raise exception 'only an owner imports the configuration' using errcode = 'DKN01';
  end if;
  if p_mode not in ('mirror', 'merge') then raise exception 'unknown import mode %', p_mode using errcode = 'DKN02', detail = 'import_mode'; end if;
  if p_configuration is null or jsonb_typeof(p_configuration) <> 'object' then
    raise exception 'malformed configuration' using errcode = 'DKN02', detail = 'configuration';
  end if;
  -- #4028: what another currency or country cannot take is left out, and named
  v_fence := public.configuration_source_fence(p_workspace_id, p_configuration);
  p_configuration := v_fence->'configuration';
  v_ws := coalesce(p_configuration->'workspace', '{}'::jsonb);
  v_t := coalesce(p_configuration->'tables', '{}'::jsonb);
  if jsonb_typeof(v_ws) <> 'object' or jsonb_typeof(v_t) <> 'object' then
    raise exception 'malformed configuration' using errcode = 'DKN02', detail = 'configuration';
  end if;

  -- VAT rates first: everything else references them by label. Upsert by
  -- (label, percent); rates the file does not name are switched off,
  -- never deleted — invoices and catalogue rows may point at them.
  if v_t ? 'vat_rates' then
    if p_mode = 'mirror' then update public.vat_rates set is_default = false where workspace_id = p_workspace_id; end if;
    for v_row in select value from jsonb_array_elements(v_t->'vat_rates') loop
      select id into v_id from public.vat_rates
       where workspace_id = p_workspace_id and label = v_row->>'label'
         and percent = (v_row->>'percent')::numeric
       order by created_at limit 1;
      if v_id is null then
        insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, group_key, outside_base, exemption_reason)
        values (p_workspace_id, v_row->>'label', (v_row->>'percent')::numeric, v_row->>'category',
                case when p_mode = 'merge' and exists (select 1 from public.vat_rates d where d.workspace_id = p_workspace_id and d.is_default) then false else coalesce((v_row->>'is_default')::boolean, false) end, coalesce((v_row->>'active')::boolean, true),
                v_row->>'group_key', coalesce((v_row->>'outside_base')::boolean, false), v_row->>'exemption_reason');
        update public.vat_rates set valid_from = coalesce((nullif(v_row->>'valid_from', ''))::date, '1900-01-01'::date),
               valid_to = (nullif(v_row->>'valid_to', ''))::date
         where workspace_id = p_workspace_id and label = v_row->>'label' and percent = (v_row->>'percent')::numeric;
      else
        update public.vat_rates set category = v_row->>'category',
               is_default = case when p_mode = 'merge' then is_default or (coalesce((v_row->>'is_default')::boolean, false) and not exists (select 1 from public.vat_rates d where d.workspace_id = p_workspace_id and d.is_default and d.id <> v_id)) else coalesce((v_row->>'is_default')::boolean, false) end,
               active = coalesce((v_row->>'active')::boolean, true),
               group_key = v_row->>'group_key',
               outside_base = coalesce((v_row->>'outside_base')::boolean, false),
               exemption_reason = v_row->>'exemption_reason',
               valid_from = coalesce((nullif(v_row->>'valid_from', ''))::date, valid_from),
               valid_to = (nullif(v_row->>'valid_to', ''))::date
         where id = v_id;
      end if;
    end loop;
    update public.vat_rates r set active = false where p_mode = 'mirror' and r.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'vat_rates') e
                        where e.value->>'label' = r.label and (e.value->>'percent')::numeric = r.percent);
    -- #985 — the family, by label, once every version exists.
    for v_row in select value from jsonb_array_elements(v_t->'vat_rates') loop
      if nullif(v_row->>'supersedes', '') is not null then
        update public.vat_rates r set supersedes_id = public.vat_rate_id_by_label(p_workspace_id, v_row->>'supersedes')
         where r.workspace_id = p_workspace_id and r.label = v_row->>'label' and r.percent = (v_row->>'percent')::numeric;
      end if;
    end loop;
  end if;

  -- The workspace's own columns: only the keys the file carries change.
  update public.workspaces w set
    address = case when v_ws ? 'address' then v_ws->>'address' else w.address end,
    street = case when v_ws ? 'street' then v_ws->>'street' else w.street end,
    postal_code = case when v_ws ? 'postal_code' then v_ws->>'postal_code' else w.postal_code end,
    city = case when v_ws ? 'city' then v_ws->>'city' else w.city end,
    default_locale = case when v_ws ? 'default_locale' then v_ws->>'default_locale' else w.default_locale end,
    whatsapp_group = case when v_ws ? 'whatsapp_group' then v_ws->>'whatsapp_group' else w.whatsapp_group end,
    desk_opacity = case when v_ws ? 'desk_opacity' then (v_ws->>'desk_opacity')::smallint else w.desk_opacity end,
    -- #3852 -- '' follows the country; a paper the country does not allow
    -- leaves the target's own.
    paper = case
      when not v_ws ? 'paper' then w.paper
      when nullif(btrim(v_ws->>'paper'), '') is null then null
      when (public.country_papers(w.country_code, public.workspace_today(w.id)) -> 'papers') ? btrim(v_ws->>'paper')
        then btrim(v_ws->>'paper')
      else w.paper
    end,
    invitation_template = case when v_ws ? 'invitation_template' then v_ws->>'invitation_template' else w.invitation_template end,
    invitation_templates = case when v_ws ? 'invitation_templates' then v_ws->'invitation_templates' else w.invitation_templates end,
    vat_regime = case when v_ws ? 'vat_regime' then v_ws->>'vat_regime' else w.vat_regime end,
    vat_id = case when v_ws ? 'vat_id' then v_ws->>'vat_id' else w.vat_id end,
    legal_id = case when v_ws ? 'legal_id' then v_ws->>'legal_id' else w.legal_id end,
    tax_exemption_reason = case when v_ws ? 'tax_exemption_reason' then v_ws->>'tax_exemption_reason' else w.tax_exemption_reason end,
    vat_account = case when v_ws ? 'vat_account' then v_ws->>'vat_account' else w.vat_account end,
    subscription_vat_rate_id = case when v_ws ? 'subscription_vat_rate'
      then public.import_vat_rate_id(p_workspace_id, v_ws->>'subscription_vat_rate', w.subscription_vat_rate_id) else w.subscription_vat_rate_id end,
    booking_rules = case when v_ws ? 'booking_rules' then v_ws->'booking_rules' else w.booking_rules end,
    subscription_levels = case when v_ws ? 'subscription_levels' then v_ws->'subscription_levels' else w.subscription_levels end,
    billing_rules = case when v_ws ? 'billing_rules' then v_ws->'billing_rules' else w.billing_rules end,
    dunning_rules = case when v_ws ? 'dunning_rules' then v_ws->'dunning_rules' else w.dunning_rules end,
    invoice_legal = case when v_ws ? 'invoice_legal' then v_ws->'invoice_legal' else w.invoice_legal end,
    role_permissions = case when v_ws ? 'role_permissions' then public.guarded_role_permissions(p_workspace_id, v_ws->'role_permissions', w.role_permissions) else w.role_permissions end,
    invoice_pdf_template = case when v_ws ? 'invoice_pdf_template' then v_ws->'invoice_pdf_template' else w.invoice_pdf_template end,
    feature_flags = case when v_ws ? 'feature_flags' then public.imported_feature_flags(v_ws->'feature_flags') else w.feature_flags end,
    payment_instructions = case when v_ws ? 'payment_instructions' then v_ws->'payment_instructions' else w.payment_instructions end,
    lexicon = case when v_ws ? 'lexicon' then public.imported_lexicon(w.lexicon, v_ws->'lexicon', p_mode) else w.lexicon end,
    branding = case when v_ws ? 'branding' then public.imported_branding(w.branding, v_ws->'branding', p_mode) else w.branding end
  where w.id = p_workspace_id;

  if v_t ? 'fee_bands' then
    if p_mode = 'mirror' or jsonb_array_length(v_t->'fee_bands') > 0 then delete from public.fee_bands where workspace_id = p_workspace_id; end if;
    insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
    select p_workspace_id, (e.value->>'from_pct')::int, (e.value->>'to_pct')::int,
           (e.value->>'fee_cents')::int, coalesce((e.value->>'overage_fee_cents')::int, 0)
      from jsonb_array_elements(v_t->'fee_bands') e;
  end if;

  if v_t ? 'packages' then
    for v_row in select value from jsonb_array_elements(v_t->'packages') loop
      select id into v_id from public.packages where workspace_id = p_workspace_id and name = v_row->>'name' order by created_at limit 1;
      if v_id is null then
        insert into public.packages (workspace_id, name, days, price_cents, active, vat_rate_id)
        values (p_workspace_id, v_row->>'name', (v_row->>'days')::int, (v_row->>'price_cents')::int,
                coalesce((v_row->>'active')::boolean, true), public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate'));
      else
        update public.packages set days = (v_row->>'days')::int, price_cents = (v_row->>'price_cents')::int,
               active = coalesce((v_row->>'active')::boolean, true),
               vat_rate_id = public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id)
         where id = v_id;
      end if;
    end loop;
    update public.packages p set active = false where p_mode = 'mirror' and p.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'packages') e where e.value->>'name' = p.name);
  end if;

  if v_t ? 'services' then
    for v_row in select value from jsonb_array_elements(v_t->'services') loop
      select id into v_id from public.services where workspace_id = p_workspace_id and name = v_row->>'name' order by created_at limit 1;
      if v_id is null then
        insert into public.services (workspace_id, name, price_cents, active, stock, stockable, vat_rate_id)
        values (p_workspace_id, v_row->>'name', (v_row->>'price_cents')::int, coalesce((v_row->>'active')::boolean, true),
                case when public.stock_initialized(p_workspace_id) then null else (v_row->>'stock')::int end,
                (v_row->>'stock') is not null,
                public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate'));
      else
        update public.services set price_cents = (v_row->>'price_cents')::int,
               active = coalesce((v_row->>'active')::boolean, true), stock = case when public.stock_initialized(p_workspace_id) then stock else (v_row->>'stock')::int end,
               stockable = stockable or (v_row->>'stock') is not null,
               vat_rate_id = public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id)
         where id = v_id;
      end if;
    end loop;
    -- #2354 — the class travels; a file written before it keeps the target's.
    update public.services s
       set supply_class = e.value->>'supply_class'
      from jsonb_array_elements(v_t->'services') e
     where s.workspace_id = p_workspace_id and s.name = e.value->>'name'
       and e.value->>'supply_class' in ('property', 'general');
    update public.services s set active = false where p_mode = 'mirror' and s.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'services') e where e.value->>'name' = s.name);
  end if;

  if v_t ? 'plans' then
    for v_row in select value from jsonb_array_elements(v_t->'plans') loop
      select id into v_id from public.plans where workspace_id = p_workspace_id and name = v_row->>'name' order by created_at limit 1;
      if v_id is null then
        insert into public.plans (workspace_id, name, base_fee_cents, included_half_days, overage_fee_cents, active)
        values (p_workspace_id, v_row->>'name', (v_row->>'base_fee_cents')::int, (v_row->>'included_half_days')::int,
                (v_row->>'overage_fee_cents')::int, coalesce((v_row->>'active')::boolean, true));
      else
        update public.plans set base_fee_cents = (v_row->>'base_fee_cents')::int,
               included_half_days = (v_row->>'included_half_days')::int,
               overage_fee_cents = (v_row->>'overage_fee_cents')::int,
               active = coalesce((v_row->>'active')::boolean, true)
         where id = v_id;
      end if;
    end loop;
    update public.plans p set active = false where p_mode = 'mirror' and p.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'plans') e where e.value->>'name' = p.name);
  end if;

  if v_t ? 'credit_products' then
    for v_row in select value from jsonb_array_elements(v_t->'credit_products') loop
      select id into v_id from public.credit_products
       where workspace_id = p_workspace_id and name = v_row->>'name'
       order by created_at limit 1;
      if v_id is null then
        insert into public.credit_products (workspace_id, name, half_days, price_cents,
                                            validity_months, active, sort_order, vat_rate_id)
        values (p_workspace_id, v_row->>'name', (v_row->>'half_days')::int,
                coalesce((v_row->>'price_cents')::int, 0),
                (v_row->>'validity_months')::int,
                coalesce((v_row->>'active')::boolean, true),
                coalesce((v_row->>'sort_order')::int, 0),
                public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate'));
      else
        update public.credit_products set half_days = (v_row->>'half_days')::int,
               price_cents = coalesce((v_row->>'price_cents')::int, 0),
               validity_months = (v_row->>'validity_months')::int,
               active = coalesce((v_row->>'active')::boolean, true),
               sort_order = coalesce((v_row->>'sort_order')::int, 0),
               vat_rate_id = public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id)
         where id = v_id;
      end if;
    end loop;
    -- Deactivate, never delete: a sale points at the product it was.
    update public.credit_products c set active = false
     where p_mode = 'mirror' and c.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'credit_products') e
                        where e.value->>'name' = c.name);
  end if;

  if v_t ? 'workspace_roles' then
    perform public.workspace_roles_import(
      p_workspace_id, v_t->'workspace_roles', p_mode);
  end if;

  if v_t ? 'workspace_field_definitions' then
    perform public.field_definitions_import(
      p_workspace_id, v_t->'workspace_field_definitions', p_mode);
  end if;

  if v_t ? 'closure_days' then
    if p_mode = 'mirror' then delete from public.closure_days where workspace_id = p_workspace_id; end if;
    insert into public.closure_days (workspace_id, day, reason)
    select p_workspace_id, (e.value->>'day')::date, coalesce(e.value->>'reason', '')
      from jsonb_array_elements(v_t->'closure_days') e
    on conflict (workspace_id, day) do nothing;
  end if;

  if v_t ? 'validation_policies' then
    if p_mode = 'mirror' then delete from public.validation_policies where workspace_id = p_workspace_id
      and event_type not in (select e.value->>'event_type' from jsonb_array_elements(v_t->'validation_policies') e
                              where coalesce((e.value->>'named_validators')::boolean, false)); end if;
    insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate, owner_required,
        auto_validate_admin, auto_validate_owner, validator_scope, owner_may_self_validate, sequential, min_amount_cents)
    select p_workspace_id, e.value->>'event_type', (e.value->>'required_count')::int,
           coalesce((e.value->>'admins_may_validate')::boolean, true), coalesce((e.value->>'owner_required')::boolean, false),
           coalesce((e.value->>'auto_validate_admin')::boolean, false), coalesce((e.value->>'auto_validate_owner')::boolean, false),
           e.value->>'validator_scope', coalesce((e.value->>'owner_may_self_validate')::boolean, false),
           coalesce((e.value->>'sequential')::boolean, false), coalesce((e.value->>'min_amount_cents')::int, 0)
      from jsonb_array_elements(v_t->'validation_policies') e
     where not coalesce((e.value->>'named_validators')::boolean, false)
    on conflict on constraint validation_policies_workspace_id_event_type_key do update set required_count = excluded.required_count, admins_may_validate = excluded.admins_may_validate, owner_required = excluded.owner_required, auto_validate_admin = excluded.auto_validate_admin, auto_validate_owner = excluded.auto_validate_owner, validator_scope = excluded.validator_scope, owner_may_self_validate = excluded.owner_may_self_validate, sequential = excluded.sequential;
    update public.validation_policies v set min_amount_cents = (e.value->>'min_amount_cents')::int
      from jsonb_array_elements(v_t->'validation_policies') e
     where v.workspace_id = p_workspace_id and v.event_type = e.value->>'event_type'
       and e.value ? 'min_amount_cents' and not coalesce((e.value->>'named_validators')::boolean, false);
  end if;

  if v_t ? 'sites' then
    -- The default site stands for the business itself, so the file's default site is this business's, whatever the two are
    -- called: a second one would take over its documents. Its country stays the business's. A merge leaves it alone when
    -- the names differ: the file then speaks of another business's address.
    for v_row in select value from jsonb_array_elements(v_t->'sites') loop
      select id into v_id from public.sites
       where workspace_id = p_workspace_id
         and (name = v_row->>'name' or (is_default and coalesce((v_row->>'is_default')::boolean, false)))
       order by (is_default and coalesce((v_row->>'is_default')::boolean, false)) desc, created_at limit 1;
      continue when p_mode = 'merge'
        and exists (select 1 from public.sites s where s.id = v_id and s.is_default and s.name <> v_row->>'name');
      if v_id is null then
        insert into public.sites (workspace_id, name, street, postal_code, city, country_code, legal_id, is_default, sort_order, vat_id, tax_exemption_reason, subdivision)
        values (p_workspace_id, v_row->>'name', coalesce(v_row->>'street', ''), coalesce(v_row->>'postal_code', ''), coalesce(v_row->>'city', ''),
                coalesce(v_row->>'country_code', ''), coalesce(v_row->>'legal_id', ''), coalesce((v_row->>'is_default')::boolean, false),
                coalesce((v_row->>'sort_order')::int, 0), coalesce(v_row->>'vat_id', ''), coalesce(v_row->>'tax_exemption_reason', ''),
                public.subdivision_code(v_row->>'subdivision'));
      else
        update public.sites set name = v_row->>'name',
               street = coalesce(v_row->>'street', ''), postal_code = coalesce(v_row->>'postal_code', ''),
               city = coalesce(v_row->>'city', ''),
               country_code = case when is_default and country_code <> '' then country_code
                                   else coalesce(v_row->>'country_code', '') end,
               subdivision = public.subdivision_code(v_row->>'subdivision'),
               legal_id = coalesce(v_row->>'legal_id', ''),
               sort_order = coalesce((v_row->>'sort_order')::int, 0), vat_id = coalesce(v_row->>'vat_id', ''),
               tax_exemption_reason = coalesce(v_row->>'tax_exemption_reason', '')
         where id = v_id;
      end if;
    end loop;
  end if;

  if v_t ? 'accessories' then
    for v_row in select value from jsonb_array_elements(v_t->'accessories') loop
      select id into v_id from public.accessories where workspace_id = p_workspace_id and name = v_row->>'name' order by created_at limit 1;
      if v_id is null then
        insert into public.accessories (workspace_id, name, supplement_cents, active, sort_order, vat_rate_id)
        values (p_workspace_id, v_row->>'name', coalesce((v_row->>'supplement_cents')::int, 0), coalesce((v_row->>'active')::boolean, true),
                coalesce((v_row->>'sort_order')::int, 0), public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate'));
      else
        update public.accessories set supplement_cents = coalesce((v_row->>'supplement_cents')::int, 0),
               active = coalesce((v_row->>'active')::boolean, true), sort_order = coalesce((v_row->>'sort_order')::int, 0),
               vat_rate_id = public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id)
         where id = v_id;
      end if;
    end loop;
    update public.accessories a set active = false where p_mode = 'mirror' and a.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'accessories') e where e.value->>'name' = a.name);
  end if;

  if v_t ? 'workspace_documents' then
    if p_mode = 'mirror' then delete from public.workspace_documents where workspace_id = p_workspace_id; end if;
    insert into public.workspace_documents (workspace_id, title, category, provider, url, min_role)
    select p_workspace_id, e.value->>'title', e.value->>'category', e.value->>'provider', e.value->>'url', e.value->>'min_role'
      from jsonb_array_elements(v_t->'workspace_documents') e
     where p_mode = 'mirror' or not exists (select 1 from public.workspace_documents d where d.workspace_id = p_workspace_id and d.title = e.value->>'title' and d.url = e.value->>'url');
  end if;

  if v_t ? 'number_sequences' then
    for v_row in select value from jsonb_array_elements(v_t->'number_sequences') loop
      -- A pair that restarts more often than it prints its date would
      -- re-issue numbers in the target (#1320). Refused, never applied.
      if not public.number_sequence_pair_valid(v_row->>'date_part', v_row->>'reset') then
        raise exception 'number series %: a series cannot restart more often than it prints its date', v_row->>'journal'
          using errcode = 'DKN02', detail = 'number_series';
      end if;
      select * into v_seq from public.number_sequences
       where workspace_id = p_workspace_id and journal = v_row->>'journal';
      if v_seq.journal is null then
        -- Never issued here: the format lands whole, the counter starts.
        insert into public.number_sequences (workspace_id, journal, prefix, suffix, date_part, digits, reset, gapless)
        values (p_workspace_id, v_row->>'journal', coalesce(v_row->>'prefix', ''), coalesce(v_row->>'suffix', ''),
                coalesce(v_row->>'date_part', 'year'), coalesce((v_row->>'digits')::int, 4),
                coalesce(v_row->>'reset', 'yearly'), coalesce((v_row->>'gapless')::boolean, true));
      else
        -- Already issued: taking the date away could repeat a number.
        if v_seq.next_value > 1
           and public.number_sequence_date_rank(coalesce(v_row->>'date_part', v_seq.date_part)) < public.number_sequence_date_rank(v_seq.date_part)
           and coalesce(v_row->>'prefix', v_seq.prefix) = v_seq.prefix
           and coalesce(v_row->>'suffix', v_seq.suffix) = v_seq.suffix then
          raise exception 'number series %: removing the date from a series that already issued numbers could repeat one', v_row->>'journal'
            using errcode = 'DKN02', detail = 'number_series';
        end if;
        -- Format only. period_key and next_value are the target's own.
        update public.number_sequences set
          prefix = coalesce(v_row->>'prefix', prefix), suffix = coalesce(v_row->>'suffix', suffix),
          date_part = coalesce(v_row->>'date_part', date_part), digits = coalesce((v_row->>'digits')::int, digits),
          reset = coalesce(v_row->>'reset', reset), gapless = coalesce((v_row->>'gapless')::boolean, gapless)
         where workspace_id = p_workspace_id and journal = v_row->>'journal';
      end if;
    end loop;
  end if;

  return public.export_workspace_configuration(p_workspace_id)
    || case when jsonb_array_length(v_fence->'refused') > 0
         then jsonb_build_object('refused', v_fence->'refused') else '{}'::jsonb end;
end $function$;
revoke execute on function public.import_workspace_configuration(uuid, jsonb, text) from public, anon;

-- ── the businesses of before ───────────────────────────────────────────────────────────────────────────────────────
-- After the periods above were marked: that mark asks who had no default site until here.
do $do$
begin
  perform public.ensure_default_site(w.id) from public.workspaces w
   where not exists (select 1 from public.sites s where s.workspace_id = w.id and s.is_default);
end;
$do$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1286);
