-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (five new functions and a trigger on invoices; standalone_invoice_issue_core and invoice_essentials_missing patched by
-- anchor; workspace_readiness, invoice_legal_language_freeze and invoice_issue_format_locale restated; no column, no
-- signature)
--
-- #5113 -- one issuer country per business, the same on both issuing paths.
--   * member_issuer_country: the country a new document of a member is issued from, in one place. It is the rule both
--     paths already wrote into the seller party: the member's document site when it is a site other than the default
--     one and names a country, else the business. A site with no country follows the business.
--     standalone_invoice_issue_core reads it: its first sales-tax check read the business's country while the rest of it
--     read the site's, and now reads the same country as the rest (create_invoice already wrote the same rule inline).
--   * invoice_issuer_country stays the one reader of an issued document's country (0768): the essentials check, the
--     document language and the format locale read it instead of their own copy of it, so an invoice already issued
--     keeps the country it was issued under.
--   * site_needs_house (ADR 0052, decision 3): a site in another country whose currency is not the business's is a
--     house, not a site. A site in another country with the business's own currency keeps working as a site.
--   * invoice_issuer_refusals, read by invoice_essentials_missing, which both paths call before a number is taken and
--     before anything is posted: `seller_site_needs_house` when the member's document site is such a site, and
--     `seller_site_changed` when the site or the business changed after the seller party was read.
--   * invoice_issuer_hold (before insert on invoices): the new invoice holds its business's row (for share) until it
--     commits, so a change of the business's country waits and then meets the invoice (workspaces_money_locale_guard,
--     DK423); one committed just before is refused (`seller_site_changed`) when the seller is the business's own.
--   * workspace_readiness: the legal identity step names the sites that need a house (`site_needs_house`, with their
--     count, opening the sites page), so the owner sees each one and decides: give it the business's country, move its
--     members to another site, or add the house. Nothing is moved, rewritten or created by itself; an invoice already
--     issued from such a site keeps its bytes and its corrections.
-- Refusals: DKI01 invoice_essentials_missing, detail `seller_site_needs_house` or `seller_site_changed` (the app words
-- them; an app of the last release shows the key as its own text, as for any key it does not know).
-- What an app of the last release does after the change: it issues as before; a member whose site is in another
-- country with another currency is refused with a key it shows as text.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if position(p_old in p_def) > 0 then
    return replace(p_def, p_old, p_new);
  end if;
  -- Trimmed first: a leading run would swallow the newline that ends a
  -- preceding `--` comment and comment the patched line out.
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'), 'g');
  return case when v_out = p_def then null else v_out end;
end
$f$;

revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

-- ── the country a new document of [p_member_id] is issued from ─────────────────────────────────────────────────────
create or replace function public.member_issuer_country(p_workspace_id uuid, p_member_id uuid)
returns text
language sql stable security definer set search_path = public as $fn$
  -- #5113: the member's document site when it is not the default one and names a country, else the business
  select case when s.id is not null and not s.is_default and coalesce(s.country_code, '') <> ''
              then s.country_code else coalesce(w.country_code, '') end
    from public.workspaces w
    left join lateral public.document_site_for_member(p_member_id) s on true
   where w.id = p_workspace_id;
$fn$;

revoke execute on function public.member_issuer_country(uuid, uuid) from public, anon, authenticated;

-- ── whether [p_site] is a house rather than a site (ADR 0052, decision 3) ───────────────────────────────────────────
create or replace function public.site_needs_house(p_site sites)
returns boolean
language sql stable security definer set search_path = public as $fn$
  -- #5113: another country whose currency is not the business's; a country without a currency of its own counts as one
  select coalesce(p_site.id is not null and not p_site.is_default
                  and coalesce(p_site.country_code, '') <> ''
                  and upper(p_site.country_code) <> upper(w.country_code)
                  and (select c.value ->> 'currency' from public.tax_reference c
                        where c.domain = 'country' and c.key = 'catalogue' and c.country = upper(p_site.country_code)
                          and c.valid_from <= public.workspace_today(w.id)
                          and (c.valid_to is null or c.valid_to > public.workspace_today(w.id))
                        order by c.valid_from desc limit 1) is distinct from w.currency_code, false)
    from public.workspaces w where w.id = p_site.workspace_id;
$fn$;

revoke execute on function public.site_needs_house(sites) from public, anon, authenticated;

-- ── how many sites of [p_workspace_id] need a house ─────────────────────────────────────────────────────────────────
create or replace function public.workspace_sites_needing_house(p_workspace_id uuid)
returns integer
language sql stable security definer set search_path = public as $fn$
  select count(*)::int from public.sites s
   where s.workspace_id = p_workspace_id and public.site_needs_house(s);
$fn$;

revoke execute on function public.workspace_sites_needing_house(uuid) from public, anon, authenticated;

-- ── what refuses a new document whose seller party is [p_parties] ───────────────────────────────────────────────────
create or replace function public.invoice_issuer_refusals(p_workspace_id uuid, p_parties jsonb)
returns text[]
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_ws public.workspaces;
  v_site public.sites;
  v_site_id uuid;
  v_country text;
begin
  -- #5113: a seller party an issuing path built (it names its site, or none) against the business and the site as they
  -- stand now; a party of another making (no site named) is not compared
  if not coalesce(p_parties -> 'seller' ? 'site_id', false) then
    return '{}'::text[];
  end if;
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  begin
    v_site_id := nullif(p_parties #>> '{seller,site_id}', '')::uuid;
  exception when invalid_text_representation then
    v_site_id := null;
  end;
  if v_site_id is not null then
    select * into v_site from public.sites s where s.id = v_site_id and s.workspace_id = p_workspace_id;
  end if;
  v_country := case when v_site.id is not null and not v_site.is_default and coalesce(v_site.country_code, '') <> ''
                    then v_site.country_code else coalesce(v_ws.country_code, '') end;
  if upper(coalesce(p_parties #>> '{seller,country}', '')) <> upper(v_country) then
    return array['seller_site_changed'];
  end if;
  if public.site_needs_house(v_site) then
    return array['seller_site_needs_house'];
  end if;
  return '{}'::text[];
end;
$fn$;

revoke execute on function public.invoice_issuer_refusals(uuid, jsonb) from public, anon, authenticated;

-- ── a new invoice holds its business's row until it commits ─────────────────────────────────────────────────────────
-- #5113: a change of the business's country waits for the invoice and then meets it (workspaces_money_locale_guard,
-- DK423); one committed between the issuing path's reading and this insert is refused here, when the seller party is
-- the business's own (its default site, or none).
create or replace function public.invoice_issuer_hold()
returns trigger
language plpgsql security definer set search_path = public as $fn$
declare
  v_country text;
begin
  select w.country_code into v_country from public.workspaces w where w.id = new.workspace_id for share;
  if coalesce((new.parties #>> '{seller,site_default}')::boolean, false)
     and upper(coalesce(new.parties #>> '{seller,country}', '')) <> upper(coalesce(v_country, '')) then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'seller_site_changed';
  end if;
  return new;
end;
$fn$;

revoke execute on function public.invoice_issuer_hold() from public, anon, authenticated;

drop trigger if exists invoice_issuer_hold on public.invoices;
create trigger invoice_issuer_hold
  before insert on public.invoices
  for each row execute function public.invoice_issuer_hold();

-- ── the document language and the format locale read the one reader of an issued document's country ─────────────────
-- restates 0753
create or replace function public.invoice_legal_language_freeze()
returns trigger
language plpgsql security definer set search_path = public as $fn$
declare
  v_country text;
  v_subdivision text;
  v_day date;
begin
  -- The rules in force on the invoice's own day of issue, in its business's
  -- zone: a replay decides what the issue decided. #5113: the country is
  -- invoice_issuer_country's.
  select public.invoice_issuer_country(new.workspace_id, new.legal_snapshot),
         coalesce(nullif(new.parties #>> '{seller,subdivision}', ''), w.invoice_legal ->> 'subdivision', ''),
         (coalesce(new.issued_at, now()) at time zone w.timezone)::date
    into v_country, v_subdivision, v_day
    from public.workspaces w where w.id = new.workspace_id;
  new.document_language := public.invoice_document_language(
    new.workspace_id, new.member_id, v_country, v_subdivision, v_day);
  new.format_locale := new.document_language || '_' || v_country;
  return new;
end;
$fn$;

revoke execute on function public.invoice_legal_language_freeze() from public, anon, authenticated;

-- restates 1050
create or replace function public.invoice_issue_format_locale(p_workspace_id uuid, p_member_id uuid, p_parties jsonb,
                                                              p_at timestamp with time zone)
returns text
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_country text;
  v_subdivision text;
  v_day date;
begin
  -- what invoice_legal_language_freeze reads (0753), over the legal snapshot invoice_legal_freeze writes before it
  select public.invoice_issuer_country(p_workspace_id,
           public.invoice_legal_snapshot(p_workspace_id, p_member_id, p_parties)),
         coalesce(nullif(p_parties #>> '{seller,subdivision}', ''), w.invoice_legal ->> 'subdivision', ''),
         (coalesce(p_at, now()) at time zone w.timezone)::date
    into v_country, v_subdivision, v_day
    from public.workspaces w where w.id = p_workspace_id;
  return public.invoice_document_language(p_workspace_id, p_member_id, v_country, v_subdivision, v_day)
    || '_' || v_country;
end;
$fn$;

revoke execute on function public.invoice_issue_format_locale(uuid, uuid, jsonb, timestamp with time zone)
  from public, anon, authenticated;

-- ── workspace_readiness, whole ──────────────────────────────────────────────────────────────────────────────────
-- At its ceiling of anchored patches: restated from its snapshot (supabase/schema/functions, pg_get_functiondef of the
-- replayed schema), which carries every patch since 0399. Against that body, the legal identity step names the sites that
-- need a house, and the refusal of a caller who does not configure the business carries DKN01 (its words unchanged).
-- restates 0399: 9 of 194 lines change
CREATE OR REPLACE FUNCTION public.workspace_readiness(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w public.workspaces;
  v_seats integer;
  v_members integer;
  v_invitations integer;
  v_pricing boolean;
  v_payments boolean;
  v_local jsonb;
  v_gap jsonb;
  v_policies integer;
  v_short jsonb;
  v_exposed boolean;
  v_eligibility text;
  v_booked boolean;
  v_export timestamptz;
  v_recent boolean;
  v_invoicing boolean;
  v_identity boolean;
  v_everyday integer;
  v_out jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace sees how ready it is' using errcode = 'DKN01';
  end if;
  select * into w from public.workspaces where id = p_workspace_id;
  select count(*) into v_seats from public.seats where workspace_id = p_workspace_id;
  select count(*) into v_members from public.members where workspace_id = p_workspace_id and status = 'active' and not public.is_sample_record('members', members.id);
  select count(*) into v_invitations from public.invitations where workspace_id = p_workspace_id;
  v_pricing := exists (select 1 from public.fee_bands where workspace_id = p_workspace_id)
            or coalesce(jsonb_typeof(w.subscription_levels) = 'object' and w.subscription_levels <> '{}'::jsonb, false);
  v_payments := exists (select 1 from jsonb_each_text(coalesce(w.payment_instructions, '{}'::jsonb)) e where trim(e.value) <> '')
             or exists (select 1 from public.payment_credentials c where c.workspace_id = p_workspace_id);
  -- #1636 — what the features switched on still need locally (0280),
  -- as one section: its first gap is where it is set up.
  v_local := public.workspace_local_readiness(p_workspace_id);
  -- #2332 (0399) — under invoicing the legal identity is its own REQUIRED
  -- section below, so the optional local section no longer repeats it.
  v_invoicing := public.feature_effective(p_workspace_id, 'invoicing');
  v_identity := coalesce(trim(w.legal_id), '') <> ''
            and (coalesce(trim(w.street), '') <> '' or coalesce(trim(w.address), '') <> '');
  if v_invoicing then
    v_local := coalesce((select jsonb_agg(e) from jsonb_array_elements(v_local) e
                          where e->>'slot' is distinct from 'legal_identity'), '[]'::jsonb);
  end if;
  -- #2332 (0399) — a real space starts with an empty member matrix (0373):
  -- until the owner grants makeReservations a plain member cannot book.
  -- The count is how many of the six everyday permissions members hold.
  select count(*) into v_everyday
    from jsonb_array_elements_text(case when jsonb_typeof(w.role_permissions->'member') = 'array'
                                        then w.role_permissions->'member' else '[]'::jsonb end) g
   where g in ('useMessages', 'makeReservations', 'viewCalendar', 'viewDirectory', 'viewMyMoney', 'viewDocuments');
  select e into v_gap from jsonb_array_elements(v_local) e
   where not coalesce((e->>'filled')::boolean, false) limit 1;
  -- #1636 (0294) — a validation policy nobody can satisfy leaves its
  -- requests pending forever. The pool per policy is the one the decision
  -- functions use (0135): the owner, then by scope every active member,
  -- the listed ones, or the admins it admits.
  select count(*) into v_policies from public.validation_policies where workspace_id = p_workspace_id;
  select coalesce(jsonb_agg(p.event_type), '[]'::jsonb) into v_short
    from public.validation_policies p
   where p.workspace_id = p_workspace_id
     and p.required_count > (
       select count(*) from public.members m
        where m.workspace_id = p_workspace_id and m.status = 'active'
          and (m.is_owner
               or coalesce(p.validator_scope, 'admins') = 'members'
               or (coalesce(p.validator_scope, 'admins') = 'listed'
                   and m.id = any(p.eligible_admin_ids))
               or (coalesce(p.validator_scope, 'admins') = 'admins'
                   and m.is_admin and p.admins_may_validate
                   and (cardinality(p.eligible_admin_ids) = 0
                        or m.id = any(p.eligible_admin_ids)))));
  -- #1636 (0294) — assistant access is optional, and listed only while
  -- mcpAccess is on. Two of its gates are readable here: the owner's
  -- exposure of this workspace (0271) and the caller's own current
  -- database eligibility (my_database_capabilities, 1718), which a
  -- database administrator grants once per database.
  v_exposed := exists (select 1 from public.workspace_mcp_policies mp
                        where mp.workspace_id = p_workspace_id and mp.enabled
                          and cardinality(mp.operations) > 0);
  v_eligibility := public.my_database_capabilities()->>'mcp_eligibility';
  -- #1636 (0296) — has the space been used yet: one booking that was not
  -- cancelled or released. Read, never made to find out.
  v_booked := exists (select 1 from public.reservations r
                       where r.workspace_id = p_workspace_id
                         and r.status in ('reserved', 'checked_in', 'completed') and not public.is_sample_record('reservations', r.id));
  -- #1636 (0301) — recovery evidence is a completed export the app
  -- recorded (record_workspace_export), never a checkbox: recent within
  -- 90 days, stale after, none at all otherwise.
  select max(e.recorded_at) into v_export from public.workspace_recovery_evidence e
   where e.workspace_id = p_workspace_id and e.kind = 'export';
  v_recent := v_export is not null and v_export >= now() - make_interval(days => (public.setting_value(p_workspace_id, 'readiness.recent_export_days') #>> '{}')::int);
  v_out := jsonb_build_array(
    jsonb_build_object('section', 'region_rules', 'actor', 'owner', 'required', true, 'route', '/availability',
      'state', case when coalesce(w.timezone, '') <> '' and coalesce(w.currency_code, '') <> ''
                     and case when jsonb_typeof(w.booking_rules->'open_weekdays') = 'array'
                              then jsonb_array_length(w.booking_rules->'open_weekdays') > 0 else false end
                    then 'ready' else 'needs_configuration' end),
    jsonb_build_object('section', 'resources', 'actor', 'owner', 'required', true, 'route', '/editor',
      'state', case when v_seats > 0 then 'ready' else 'needs_configuration' end, 'count', v_seats),
    jsonb_build_object('section', 'pricing', 'actor', 'owner', 'required', false, 'route', '/billing',
      'state', case when v_pricing then 'ready' else 'needs_configuration' end),
    jsonb_build_object('section', 'invitations', 'actor', 'owner', 'required', false, 'route', '/workspace-code',
      'state', case when v_members > 1 or v_invitations > 0 then 'ready' else 'needs_configuration' end,
      'count', v_members),
    jsonb_build_object('section', 'payments', 'actor', 'owner', 'required', false, 'route', '/payment-methods',
      'state', case when v_payments then 'ready' else 'needs_configuration' end),
    -- #2332 (0399) — a rule nobody can satisfy leaves its requests pending
    -- forever in EVERY domain, not only bookings: required whenever short.
    jsonb_build_object('section', 'roles_validation', 'actor', 'owner', 'required',
      jsonb_array_length(v_short) > 0,
      'route', '/validation',
      'state', case when v_policies = 0 then 'not_applicable'
                    when jsonb_array_length(v_short) > 0 then 'needs_configuration' else 'ready' end,
      'reason', case when v_policies = 0 then 'no_policies'
                     when jsonb_array_length(v_short) > 0 then 'too_few_validators' end,
      'count', jsonb_array_length(v_short)),
    jsonb_build_object('section', 'recovery', 'actor', 'operator', 'required', false,
      'route', '/workspace-settings',
      'state', case when v_recent then 'ready' else 'unverified' end,
      'reason', case when v_export is null then 'no_evidence'
                     when v_recent then 'recent_export' else 'stale_export' end,
      'recorded_at', v_export),
    -- #2332 (0399) — what members may do: required, since without
    -- makeReservations a plain member cannot book at all.
    jsonb_build_object('section', 'member_permissions', 'actor', 'owner', 'required', true,
      'route', '/roles',
      'state', case when coalesce(w.role_permissions->'member', '[]'::jsonb) ? 'makeReservations'
                    then 'ready' else 'needs_configuration' end,
      'reason', case when not coalesce(w.role_permissions->'member', '[]'::jsonb) ? 'makeReservations'
                     then 'members_cannot_book' end,
      'count', v_everyday))
    -- #2332 (0399) — invoicing on without the seller's legal identity: no
    -- invoice can be issued, so the identity is a required step.
    || case when not v_invoicing then '[]'::jsonb
       else jsonb_build_array(jsonb_build_object('section', 'legal_identity', 'actor', 'owner', 'required', true,
         'route', case when v_identity and not public.workspace_lacks_region(p_workspace_id)
                            and public.workspace_sites_needing_house(p_workspace_id) > 0
                       then '/settings/sites' else '/legal-identity' end,
         'state', case when v_identity and not public.workspace_lacks_region(p_workspace_id)
                            and public.workspace_sites_needing_house(p_workspace_id) = 0
                       then 'ready' else 'needs_configuration' end,
         -- #5113: a site in another country with another currency is a house (ADR 0052)
         'reason', case when not v_identity then 'invoicing_needs_identity'
                        when public.workspace_lacks_region(p_workspace_id) then 'seller_region'
                        when public.workspace_sites_needing_house(p_workspace_id) > 0 then 'site_needs_house' end,
         'count', public.workspace_sites_needing_house(p_workspace_id)))
       end
    || case when jsonb_array_length(v_local) = 0 then '[]'::jsonb
       else jsonb_build_array(jsonb_build_object('section', 'local_setup', 'actor', 'owner', 'required', false,
         'route', coalesce(v_gap->>'route', '/workspace-settings'),
         'state', case when v_gap is null then 'ready' else 'needs_configuration' end,
         'count', (select count(*) from jsonb_array_elements(v_local) e
                    where not coalesce((e->>'filled')::boolean, false))))
       end
    || case when not public.feature_effective(p_workspace_id, 'mcpAccess') then '[]'::jsonb
       else jsonb_build_array(jsonb_build_object('section', 'assistant', 'required', false,
         'actor', case when v_exposed then 'administrator' else 'owner' end,
         'route', case when v_exposed then '/assistants' else '/settings/assistants' end,
         'state', case when not v_exposed then 'needs_configuration'
                       when v_eligibility is distinct from 'eligible' then 'needs_operator' else 'ready' end,
         'reason', case when not v_exposed then 'not_exposed'
                        when v_eligibility is distinct from 'eligible'
                        then 'eligibility_' || coalesce(v_eligibility, 'unknown') end))
       end
    || jsonb_build_array(jsonb_build_object('section', 'first_booking', 'actor', 'owner',
         'required', false, 'route', '/reserve',
         'state', case when v_booked then 'ready' else 'needs_configuration' end));
  -- #1636 (0307) -- "I'll do it later": a section the caller set aside
  -- reads acknowledged only while it is still optional, still open, and
  -- still what it was when they set it aside (the same material revision,
  -- in this installation, for this caller). It never changes the state:
  -- an acknowledged recovery section stays unverified.
  return (
    select coalesce(jsonb_agg(
      case when not coalesce((t.e->>'required')::boolean, false)
             and t.e->>'state' not in ('ready', 'not_applicable')
             and exists (select 1 from public.readiness_acknowledgements a
                          where a.installation_id = public.installation_id()
                            and a.workspace_id = p_workspace_id
                            and a.user_id = auth.uid()
                            and a.section = t.e->>'section'
                            and a.material_revision = public.readiness_section_revision(t.e))
           then t.e || jsonb_build_object('acknowledged', true) else t.e end
      order by t.n), '[]'::jsonb)
      from jsonb_array_elements(v_out) with ordinality t(e, n));
end;
$function$;

revoke execute on function public.workspace_readiness(uuid) from public, anon;

-- ── the standalone path and the essentials ─────────────────────────────────────────────────────────────
do $patch$
declare
  v_def text;
  v_old text;
  v_new text;
  v_patched text;
  v_missing text[] := '{}';
begin
  -- standalone_invoice_issue_core: the first sales-tax check and the seller read the same country
  v_def := pg_get_functiondef('public.standalone_invoice_issue_core(uuid, members, standalone_invoice_drafts)'::regprocedure);
  v_old := $anchor$  v_seller_country := coalesce(v_ws.country_code, '');$anchor$;
  v_new := $anchor$  v_seller_country := public.member_issuer_country(p_workspace_id, v_subject.id);$anchor$;
  v_patched := pg_temp.anchor_replace(v_def, v_old, v_new);
  if v_patched is null then
    v_missing := v_missing || 'standalone_invoice_issue_core: first check'::text;
  else
    v_def := v_patched;
  end if;
  v_old := $anchor$  v_seller_country := case when v_site.id is not null and not v_site.is_default
                                and coalesce(v_site.country_code, '') <> ''
                           then v_site.country_code
                           else coalesce(v_ws.country_code, '') end;$anchor$;
  v_new := $anchor$  v_seller_country := public.member_issuer_country(p_workspace_id, v_subject.id);$anchor$;
  v_patched := pg_temp.anchor_replace(v_def, v_old, v_new);
  if v_patched is null then
    v_missing := v_missing || 'standalone_invoice_issue_core: seller country'::text;
  else
    v_def := v_patched;
  end if;
  execute v_def;

  -- invoice_essentials_missing: the issuer's country from the one reader
  v_def := pg_get_functiondef('public.invoice_essentials_missing(uuid, uuid, jsonb, jsonb)'::regprocedure);
  v_old := $anchor$  v_country := public.invoice_legal_snapshot(p_workspace_id, p_member_id, p_parties)
                 ->> 'seller_country';$anchor$;
  v_new := $anchor$  v_country := public.invoice_issuer_country(p_workspace_id,
                 public.invoice_legal_snapshot(p_workspace_id, p_member_id, p_parties));$anchor$;
  v_patched := pg_temp.anchor_replace(v_def, v_old, v_new);
  if v_patched is null then
    v_missing := v_missing || 'invoice_essentials_missing: country'::text;
  else
    v_def := v_patched;
  end if;
  -- and what refuses the issuer, on both issuing paths, before a number is taken
  v_old := $anchor$    v_missing := array_append(v_missing, 'seller_address'::text);
  end if;$anchor$;
  v_new := $anchor$    v_missing := array_append(v_missing, 'seller_address'::text);
  end if;
  -- #5113: a site that is a house, or a seller that changed while this invoice was made
  v_missing := v_missing || public.invoice_issuer_refusals(p_workspace_id, p_parties);$anchor$;
  v_patched := pg_temp.anchor_replace(v_def, v_old, v_new);
  if v_patched is null then
    v_missing := v_missing || 'invoice_essentials_missing: refusals'::text;
  else
    execute v_patched;
  end if;

  if cardinality(v_missing) > 0 then
    raise exception '1212: anchors missing: %', array_to_string(v_missing, ', ') using errcode = 'P0001';
  end if;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1212);
