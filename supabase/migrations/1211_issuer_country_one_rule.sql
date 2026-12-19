-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (four new functions; create_invoice, standalone_invoice_issue_core, invoice_essentials_missing and workspace_readiness
-- patched by anchor, invoice_legal_language_freeze and invoice_issue_format_locale restated; no column, no signature)
--
-- #5113 -- one issuer country per business, the same on both issuing paths.
--   * member_issuer_country: the country a new document of a member is issued from, in one place. It is the rule both
--     paths already wrote into the seller party: the member's document site when it is a site other than the default
--     one and names a country, else the business. A site with no country follows the business. create_invoice and
--     standalone_invoice_issue_core read it; the standalone path's first sales-tax check read the business's country
--     while the rest of it read the site's, and now reads the same country as the rest.
--   * invoice_issuer_country stays the one reader of an issued document's country (0768): the essentials check, the
--     document language and the format locale read it instead of their own copy of it, so an invoice already issued
--     keeps the country it was issued under.
--   * site_needs_house (ADR 0052, decision 3): a site in another country whose currency is not the business's is a
--     house, not a site. A site in another country with the business's own currency keeps working as a site.
--   * invoice_issuer_refusals, read by both paths with the other essentials, before a number is taken and before
--     anything is posted: `seller_site_needs_house` when the member's document site is such a site, and
--     `seller_site_changed` when the site or the business changed between the reading of the seller party and the
--     check. It holds the business's row and the site's row (for share) until the document commits, so a change of the
--     business's country waits and then meets the document (workspaces_money_locale_guard, DK423).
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
language plpgsql security definer set search_path = public as $fn$
declare
  v_ws public.workspaces;
  v_site public.sites;
  v_site_id uuid;
  v_country text;
begin
  -- #5113: the business and the site as they stand, held until the document commits: a change of either waits for it,
  -- and a change of the business's country then meets the document (workspaces_money_locale_guard)
  select * into v_ws from public.workspaces w where w.id = p_workspace_id for share;
  begin
    v_site_id := nullif(p_parties #>> '{seller,site_id}', '')::uuid;
  exception when invalid_text_representation then
    v_site_id := null;
  end;
  if v_site_id is not null then
    select * into v_site from public.sites s
     where s.id = v_site_id and s.workspace_id = p_workspace_id for share;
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

-- ── the issuing paths, the essentials and the readiness ─────────────────────────────────────────────────────────────
do $patch$
declare
  v_def text;
  v_old text;
  v_new text;
  v_patched text;
  v_missing text[] := '{}';
begin
  -- create_invoice: the seller's country from the one rule, and its refusals with the other essentials
  v_def := pg_get_functiondef('public.create_invoice(uuid, uuid, text, uuid, boolean, text, boolean, text, text, text)'::regprocedure);
  v_old := $anchor$  v_seller_country := case when v_site.id is not null and not v_site.is_default
                                and coalesce(v_site.country_code, '') <> ''
                           then v_site.country_code
                           else coalesce(v_workspace.country_code, '') end;$anchor$;
  v_new := $anchor$  v_seller_country := public.member_issuer_country(p_workspace_id, v_subject.id);$anchor$;
  v_patched := pg_temp.anchor_replace(v_def, v_old, v_new);
  if v_patched is null then
    v_missing := v_missing || 'create_invoice: seller country'::text;
  else
    v_def := v_patched;
  end if;
  v_old := $anchor$  v_essentials := v_essentials || v_st_missing;$anchor$;
  v_new := $anchor$  v_essentials := v_essentials || v_st_missing;
  -- #5113: a site that is a house, or a seller that changed while this invoice was made
  v_essentials := v_essentials || public.invoice_issuer_refusals(p_workspace_id, v_parties);$anchor$;
  v_patched := pg_temp.anchor_replace(v_def, v_old, v_new);
  if v_patched is null then
    v_missing := v_missing || 'create_invoice: refusals'::text;
  else
    execute v_patched;
  end if;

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
  v_old := $anchor$  if v_capacity_unknown then v_essentials := array_append(v_essentials, 'buyer_capacity_unknown'::text); end if;$anchor$;
  v_new := $anchor$  if v_capacity_unknown then v_essentials := array_append(v_essentials, 'buyer_capacity_unknown'::text); end if;
  -- #5113: a site that is a house, or a seller that changed while this invoice was made
  v_essentials := v_essentials || public.invoice_issuer_refusals(p_workspace_id, v_parties);$anchor$;
  v_patched := pg_temp.anchor_replace(v_def, v_old, v_new);
  if v_patched is null then
    v_missing := v_missing || 'standalone_invoice_issue_core: refusals'::text;
  else
    execute v_patched;
  end if;

  -- invoice_essentials_missing: the issuer's country from the one reader
  v_def := pg_get_functiondef('public.invoice_essentials_missing(uuid, uuid, jsonb, jsonb)'::regprocedure);
  v_old := $anchor$  v_country := public.invoice_legal_snapshot(p_workspace_id, p_member_id, p_parties)
                 ->> 'seller_country';$anchor$;
  v_new := $anchor$  v_country := public.invoice_issuer_country(p_workspace_id,
                 public.invoice_legal_snapshot(p_workspace_id, p_member_id, p_parties));$anchor$;
  v_patched := pg_temp.anchor_replace(v_def, v_old, v_new);
  if v_patched is null then
    v_missing := v_missing || 'invoice_essentials_missing'::text;
  else
    execute v_patched;
  end if;

  -- workspace_readiness: the legal identity step names the sites that need a house
  v_def := pg_get_functiondef('public.workspace_readiness(uuid)'::regprocedure);
  v_old := $anchor$         'route', '/legal-identity',
         'state', case when v_identity and not public.workspace_lacks_region(p_workspace_id)
                       then 'ready' else 'needs_configuration' end,
         'reason', case when not v_identity then 'invoicing_needs_identity'
                        when public.workspace_lacks_region(p_workspace_id) then 'seller_region' end))$anchor$;
  v_new := $anchor$         'route', case when v_identity and not public.workspace_lacks_region(p_workspace_id)
                            and public.workspace_sites_needing_house(p_workspace_id) > 0
                       then '/settings/sites' else '/legal-identity' end,
         'state', case when v_identity and not public.workspace_lacks_region(p_workspace_id)
                            and public.workspace_sites_needing_house(p_workspace_id) = 0
                       then 'ready' else 'needs_configuration' end,
         -- #5113: a site in another country with another currency is a house (ADR 0052)
         'reason', case when not v_identity then 'invoicing_needs_identity'
                        when public.workspace_lacks_region(p_workspace_id) then 'seller_region'
                        when public.workspace_sites_needing_house(p_workspace_id) > 0 then 'site_needs_house' end,
         'count', public.workspace_sites_needing_house(p_workspace_id)))$anchor$;
  v_patched := pg_temp.anchor_replace(v_def, v_old, v_new);
  if v_patched is null then
    v_missing := v_missing || 'workspace_readiness'::text;
  else
    execute v_patched;
  end if;

  if cardinality(v_missing) > 0 then
    raise exception '1211: anchors missing: %', array_to_string(v_missing, ', ') using errcode = 'P0001';
  end if;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1211);
