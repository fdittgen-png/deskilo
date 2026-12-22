-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one table; two columns of national_channel_acceptances, filled once for the businesses that issue today;
-- national_channel_accepted restated; invoice_essentials_missing patched at one asserted anchor)
--
-- Where the law routes every invoice through a national channel (the SdI, Verifactu, the KSeF, e-Factura), live issuing
-- opens with evidence from production, never with a document the channel's test environment accepted.
--   * national_channel_authorisations: the evidence the installation's operator recorded, append-only. A record names
--     the issuer (its tax numbers), the connection (a digest of the channel's configuration, never a credential), the
--     reference of the authorisation, its day, and who recorded it.
--   * national_channel_issuing_open(business, country, tax numbers): the one rule. Open while a record names this very
--     issuer and the connection that is configured now. Another issuer, or a credential saved since, closes it.
--   * An acceptance the channel gives (test or production) is still recorded, and opens nothing by itself.
--   * The businesses that issue today keep issuing: the acceptance they issue on is marked here, once, with the issuers
--     it serves today. The mark ends for an issuer when the operator records evidence naming it. Nothing but this file
--     writes a mark, so an acceptance recorded later never carries one.
--   * The operator is who runs the installation (its owner and active delegates: instance_operator_require, with the
--     second factor for a change), not the business's owner.
-- Test documents and receiving read none of this.
-- Refusals: DKI10 with its reason (channel_unknown, issuer_unknown, issuer_unnamed, connection_missing,
-- connection_changed, reference, day); DKN01 the setup state without the right to manage the integrations.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) <> length(p_old) then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

-- ── 1. who issues, and through which connection ─────────────────────────────────────────────────────────────────────
-- The country a channel belongs to, as the acceptance recorder's trigger names it.
create function public.national_channel_country(p_channel text)
returns text language sql immutable set search_path = public as $fn$
  select case p_channel when 'it_sdi' then 'IT' when 'es_verifactu' then 'ES'
                        when 'pl_ksef' then 'PL' when 'ro_efactura' then 'RO' end
$fn$;
revoke execute on function public.national_channel_country(text) from public, anon, authenticated;

-- The channel of a country; null where the app knows none.
create function public.national_channel_of(p_country text)
returns text language sql immutable set search_path = public as $fn$
  select c.channel from unnest(array['it_sdi', 'es_verifactu', 'pl_ksef', 'ro_efactura']) c(channel)
   where public.national_channel_country(c.channel) = upper(btrim(coalesce(p_country, '')))
$fn$;
revoke execute on function public.national_channel_of(text) from public, anon, authenticated;

-- An issuer by its tax numbers, however they are spaced; both blank is an issuer without a name.
create function public.national_channel_issuer(p_vat_id text, p_legal_id text)
returns text language sql immutable set search_path = public as $fn$
  select jsonb_build_array(upper(regexp_replace(coalesce(p_vat_id, ''), '[[:space:].-]', '', 'g')),
                           upper(regexp_replace(coalesce(p_legal_id, ''), '[[:space:].-]', '', 'g')))::text
$fn$;
revoke execute on function public.national_channel_issuer(text, text) from public, anon, authenticated;

-- The issuers of a business: itself, and each site that states a country or tax numbers of its own, read field by field
-- as an invoice reads its seller.
create function public.national_channel_issuers(p_workspace_id uuid)
returns table (country_code text, name text, vat_id text, legal_id text, issuer text)
language sql stable security definer set search_path = public as $fn$
  select distinct on (x.cc, x.issuer) x.cc, x.name, x.vat_id, x.legal_id, x.issuer
    from (select public.eu_country_code(p.country) as cc, p.name, p.vat_id, p.legal_id, p.rank,
                 public.national_channel_issuer(p.vat_id, p.legal_id) as issuer
            from (select w.country_code as country, w.name, coalesce(w.vat_id, '') as vat_id,
                         coalesce(w.legal_id, '') as legal_id, 0 as rank
                    from public.workspaces w where w.id = p_workspace_id
                  union all
                  select case when s.country_code <> '' then s.country_code else w.country_code end,
                         w.name || ' - ' || s.name,
                         case when s.vat_id <> '' then s.vat_id else coalesce(w.vat_id, '') end,
                         case when s.legal_id <> '' then s.legal_id else coalesce(w.legal_id, '') end, 1
                    from public.sites s join public.workspaces w on w.id = s.workspace_id
                   where s.workspace_id = p_workspace_id and not s.is_default) p) x
   order by x.cc, x.issuer, x.rank, x.name
$fn$;
revoke execute on function public.national_channel_issuers(uuid) from public, anon, authenticated;

-- The connection configured now for a channel, as a digest; null while the business has none for it. Every saved
-- credential moves updated_at, a replaced secret included, whose value the configuration never holds.
create function public.national_channel_connection(p_workspace_id uuid, p_channel text)
returns text language sql stable security definer set search_path = public as $fn$
  select encode(sha256(convert_to(jsonb_build_array(c.provider, c.config,
           extract(epoch from c.updated_at))::text, 'utf8')), 'hex')
    from public.einvoice_credentials c
   where c.workspace_id = p_workspace_id and c.provider = p_channel
$fn$;
revoke execute on function public.national_channel_connection(uuid, text) from public, anon, authenticated;

-- ── 2. the evidence ─────────────────────────────────────────────────────────────────────────────────────────────────
create table public.national_channel_authorisations (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  country_code text not null check (public.country_code_ok(country_code, false)),
  channel text not null check (channel in ('it_sdi', 'es_verifactu', 'pl_ksef', 'ro_efactura')),
  issuer text not null check (issuer <> '["", ""]'),
  issuer_name text not null,
  vat_id text not null,
  legal_id text not null,
  connection text not null check (connection ~ '^[0-9a-f]{64}$'),
  -- one short line: a reference fits, a key or a certificate does not
  reference text not null check (char_length(btrim(reference)) between 1 and 100 and reference !~ '[[:cntrl:]]'),
  authorised_on date not null,
  recorded_by uuid references auth.users (id) on delete set null,
  recorded_by_name text not null,
  recorded_at timestamptz not null default clock_timestamp()
);
select public.ensure_system_columns('national_channel_authorisations');
select public.ensure_table_guards('public.national_channel_authorisations', array['manageIntegrations']);
create index national_channel_authorisations_issuer
  on public.national_channel_authorisations (workspace_id, country_code, issuer);
comment on table public.national_channel_authorisations is
  'The production authorisations the installation''s operator recorded, never edited: the issuer, the connection as a digest, the reference, the day and the person. No credential is kept here.';

-- ── 3. who issues today keeps issuing ───────────────────────────────────────────────────────────────────────────────
-- audience: all row readers
alter table public.national_channel_acceptances
  add column kept_open_binding text,
  add column kept_open_issuers text[],
  add constraint national_channel_acceptances_kept_open_check
    check ((kept_open_binding is null) = (kept_open_issuers is null));
comment on column public.national_channel_acceptances.kept_open_binding is
  'Set once, for the businesses that issued before evidence was asked for: the binding the acceptance holds for, or * for a production acceptance, which held for any.';
comment on column public.national_channel_acceptances.kept_open_issuers is
  'The issuers that issued on this acceptance then; each until the operator records evidence naming it.';

-- The condition is the one the gate asked until now, row by row. The binding is the current one: a mark never follows a
-- later acceptance written over the same row.
-- BEGIN UPGRADE 1275
update public.national_channel_acceptances a
   set kept_open_binding = case when a.environment = 'production' then '*'
                                else public.national_channel_binding(a.workspace_id, a.channel) end,
       kept_open_issuers = array(select i.issuer from public.national_channel_issuers(a.workspace_id) i
                                  where i.country_code = a.country_code)
 where (a.environment = 'production'
        or a.receipt ->> 'binding' = public.national_channel_binding(a.workspace_id, a.channel))
   and exists (select 1 from public.national_channel_issuers(a.workspace_id) i where i.country_code = a.country_code);
-- END UPGRADE

-- How many, never which: this output may be read in a public log. The operator reads the list in the app.
do $list$
begin
  raise notice '1275: % businesses keep issuing until the operator records their authorisation',
    (select count(distinct a.workspace_id) from public.national_channel_acceptances a where a.kept_open_binding is not null);
end
$list$;

-- ── 4. the rule ─────────────────────────────────────────────────────────────────────────────────────────────────────
create function public.national_channel_kept_open(p_workspace_id uuid, p_country text, p_issuer text)
returns boolean language sql stable security definer set search_path = public as $fn$
  select not exists (select 1 from public.national_channel_authorisations r
                      where r.workspace_id = p_workspace_id and r.country_code = p_country and r.issuer = p_issuer)
     and exists (select 1 from public.national_channel_acceptances a
                  where a.workspace_id = p_workspace_id and a.country_code = p_country
                    and p_issuer = any (a.kept_open_issuers)
                    and (a.kept_open_binding = '*'
                         or a.kept_open_binding = public.national_channel_binding(p_workspace_id, a.channel)))
$fn$;
revoke execute on function public.national_channel_kept_open(uuid, text, text) from public, anon, authenticated;

create function public.national_channel_issuing_open(p_workspace_id uuid, p_country text, p_vat_id text, p_legal_id text)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.national_channel_authorisations r
                  where r.workspace_id = p_workspace_id
                    and r.country_code = upper(btrim(coalesce(p_country, '')))
                    and r.issuer = public.national_channel_issuer(p_vat_id, p_legal_id)
                    and r.connection = public.national_channel_connection(p_workspace_id, r.channel))
      or public.national_channel_kept_open(p_workspace_id, upper(btrim(coalesce(p_country, ''))),
                                           public.national_channel_issuer(p_vat_id, p_legal_id))
$fn$;
revoke execute on function public.national_channel_issuing_open(uuid, text, text, text) from public, anon, authenticated;

-- The same question for the business's own tax numbers: what the acceptance recorder answers as gate_open.
-- restates 0719
create or replace function public.national_channel_accepted(p_workspace_id uuid, p_country text)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce((select public.national_channel_issuing_open(w.id, p_country, w.vat_id, w.legal_id)
                     from public.workspaces w where w.id = p_workspace_id), false)
$fn$;
revoke execute on function public.national_channel_accepted(uuid, text) from public, anon, authenticated;

do $patch$
declare
  v_def text := pg_get_functiondef('public.invoice_essentials_missing(uuid, uuid, jsonb, jsonb)'::regprocedure);
begin
  -- the invoice's own seller, so a site with other tax numbers is another issuer
  v_def := pg_temp.anchor_replace(v_def,
    $o$public.national_channel_accepted(p_workspace_id, v_cc)$o$,
    $n$public.national_channel_issuing_open(p_workspace_id, v_cc, v_seller ->> 'vat_id', v_seller ->> 'legal_id')$n$);
  if v_def is null then raise exception 'invoice_essentials_missing: anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

-- ── 5. what is missing ──────────────────────────────────────────────────────────────────────────────────────────────
-- Each issuer of a business whose country's law names a channel: whether a test was accepted for the present
-- configuration, and whether live issuing is authorised, kept open or waiting for the operator.
create function public.national_channel_states(p_workspace_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object(
           'country', i.country_code, 'channel', c.channel, 'name', i.name, 'vat_id', i.vat_id, 'legal_id', i.legal_id,
           'connection', n.connection,
           'tested', exists (select 1 from public.national_channel_acceptances a
                              where a.workspace_id = p_workspace_id and a.country_code = i.country_code
                                and a.channel = c.channel
                                and a.receipt ->> 'binding' = public.national_channel_binding(p_workspace_id, c.channel)),
           'state', case when r.connection = n.connection then 'authorised'
                         when public.national_channel_kept_open(p_workspace_id, i.country_code, i.issuer) then 'kept_open'
                         when r.id is not null then 'changed'
                         else 'waiting' end,
           'reference', r.reference, 'authorised_on', r.authorised_on,
           'recorded_by', r.recorded_by_name, 'recorded_at', r.recorded_at)
           order by i.country_code, i.name), '[]'::jsonb)
    from public.national_channel_issuers(p_workspace_id) i
    cross join lateral (select public.national_channel_of(i.country_code) as channel) c
    cross join lateral (select public.national_channel_connection(p_workspace_id, c.channel) as connection) n
    -- the record that holds now, else the newest: a second record for an older connection never hides it
    left join lateral (select * from public.national_channel_authorisations x
                        where x.workspace_id = p_workspace_id and x.country_code = i.country_code and x.issuer = i.issuer
                        order by (x.connection is not distinct from n.connection) desc, x.recorded_at desc limit 1) r on true
   where c.channel is not null
     and coalesce((public.issuing_gate_on(i.country_code, public.workspace_today(p_workspace_id))
                     ->> 'national_channel_required')::boolean, false)
$fn$;
revoke execute on function public.national_channel_states(uuid) from public, anon, authenticated;

-- The setup page's answer, for who manages the integrations.
create function public.national_channel_state_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'manageIntegrations') then
    perform public.refuse('DKN01', null, 'not allowed to read the national channel of this business');
  end if;
  return public.national_channel_states(p_workspace_id);
end;
$fn$;
revoke execute on function public.national_channel_state_v1(uuid) from public, anon;
grant execute on function public.national_channel_state_v1(uuid) to authenticated;

-- ── 6. the operator ─────────────────────────────────────────────────────────────────────────────────────────────────
-- The issuers with a connection or a kept mark, the ones that issue without evidence first.
create function public.instance_national_channels_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.instance_operator_require(false);
  return coalesce((
    select jsonb_agg(s.e || jsonb_build_object('workspace_id', w.id)
                     order by array_position(array['kept_open', 'changed', 'waiting', 'authorised'], s.e ->> 'state'),
                              s.e ->> 'name', w.id)
      from public.workspaces w
      cross join lateral jsonb_array_elements(public.national_channel_states(w.id)) s(e)
     where s.e ->> 'connection' is not null or s.e ->> 'state' <> 'waiting'), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.instance_national_channels_v1() from public, anon;
grant execute on function public.instance_national_channels_v1() to authenticated;

-- Records the evidence for the issuer and the connection the operator was shown: either changed since, nothing is
-- recorded. The authority audit keeps the act.
create function public.instance_national_channel_authorise_v1(
  p_workspace_id uuid, p_country text, p_vat_id text, p_legal_id text, p_connection text,
  p_reference text, p_authorised_on date
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_cc text := public.eu_country_code(p_country);
  v_channel text := public.national_channel_of(public.eu_country_code(p_country));
  v_issuer record;
  v_connection text;
  v_name text;
  v_row public.national_channel_authorisations;
begin
  perform public.instance_operator_require(true);
  if v_channel is null then
    perform public.refuse('DKI10', '{"reason": "channel_unknown"}'::jsonb, 'this country names no national channel');
  end if;
  select * into v_issuer from public.national_channel_issuers(p_workspace_id) i
   where i.country_code = v_cc and i.issuer = public.national_channel_issuer(p_vat_id, p_legal_id);
  if not found then
    perform public.refuse('DKI10', '{"reason": "issuer_unknown"}'::jsonb, 'this business does not issue under these tax numbers');
  end if;
  if v_issuer.issuer = public.national_channel_issuer('', '') then
    perform public.refuse('DKI10', '{"reason": "issuer_unnamed"}'::jsonb, 'the issuer states no tax number');
  end if;
  -- held until the record is written: credentials saved meanwhile wait, and then close it
  perform 1 from public.einvoice_credentials c where c.workspace_id = p_workspace_id for share;
  v_connection := public.national_channel_connection(p_workspace_id, v_channel);
  if v_connection is null then
    perform public.refuse('DKI10', '{"reason": "connection_missing"}'::jsonb, 'the business has no connection to this channel');
  end if;
  if v_connection is distinct from p_connection then
    perform public.refuse('DKI10', '{"reason": "connection_changed"}'::jsonb, 'the connection changed since it was read');
  end if;
  if char_length(btrim(coalesce(p_reference, ''))) not between 1 and 100 or p_reference ~ '[[:cntrl:]]' then
    perform public.refuse('DKI10', '{"reason": "reference"}'::jsonb, 'the reference is one line of 1 to 100 characters');
  end if;
  if p_authorised_on is null or p_authorised_on > public.workspace_today(p_workspace_id) then
    perform public.refuse('DKI10', '{"reason": "day"}'::jsonb, 'the day of the authorisation is today or earlier');
  end if;
  select coalesce(nullif(public.profile_full_name(p), ''), nullif(p.display_name, ''), '') into v_name
    from public.profiles p where p.id = auth.uid();
  insert into public.national_channel_authorisations
    (workspace_id, country_code, channel, issuer, issuer_name, vat_id, legal_id, connection, reference, authorised_on,
     recorded_by, recorded_by_name)
  values (p_workspace_id, v_cc, v_channel, v_issuer.issuer, v_issuer.name, v_issuer.vat_id, v_issuer.legal_id,
          v_connection, btrim(p_reference), p_authorised_on, auth.uid(), coalesce(v_name, ''))
  returning * into v_row;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'national_channel_authorised', 'instance:' || auth.uid(),
          jsonb_build_object('authorisation_id', v_row.id, 'workspace_id', p_workspace_id, 'country', v_cc,
                             'channel', v_channel));
  return jsonb_build_object('id', v_row.id, 'recorded_at', v_row.recorded_at);
end;
$fn$;
revoke execute on function public.instance_national_channel_authorise_v1(uuid, text, text, text, text, text, date)
  from public, anon;
grant execute on function public.instance_national_channel_authorise_v1(uuid, text, text, text, text, text, date)
  to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1275);
