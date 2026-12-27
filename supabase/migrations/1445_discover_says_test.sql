-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A visitor sees which published business is a test, and meets a business and its test side once.
--
--   * The published card of a test business carries `"test": true`. A real one carries nothing, so an answer without the
--     field means "not said". The card names neither the other side of a pair nor that there is one.
--   * public_workspace_listing_v1 answers the published cards without the test side of a business whose real side is published.
--     The table stays as it is: an app of before reads it, and a page opened by its address reads its card there.
--   * The descriptor names that list (directory.workspaces.listed), so an app asks only a server that has it.

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- The mark stands outside the choice between the whole card and the short one, so that both say it.
do $do$
declare v_def text := pg_get_functiondef('public.refresh_public_workspace_card(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, 'else d.doc end as card) c',
    $n$else d.doc end || case when w.environment = 'dev' then '{"test": true}'::jsonb else '{}'::jsonb end as card) c$n$);
  if v_def is null then raise exception 'refresh_public_workspace_card is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

-- A business that becomes a test, or stops being one, says so at once: the environment joins the columns that write the card.
drop trigger if exists refresh_public_workspace on public.workspaces;
create trigger refresh_public_workspace after update of name, feature_flags, booking_rules, currency_code, address, street,
  postal_code, city, invoice_legal, visibility, visibility_set_at, vat_regime, country_code, timezone, environment
  on public.workspaces for each row execute function public.refresh_public_profile_cards();

-- The cards that are published now.
do $do$
declare v_id uuid;
begin
  for v_id in select c.workspace_id from public.public_workspace_cards c
               join public.workspaces w on w.id = c.workspace_id where w.environment = 'dev' loop
    perform public.refresh_public_workspace_card(v_id);
  end loop;
end $do$;

-- The published businesses as Discover lists them. The test side is left out before the caller's filters and its page are
-- applied: a filter that hides the real side does not bring the test side back, and a page is never shorter than asked for.
-- It reads the pair with the rights of its owner, because a visitor may not, and answers only what a card says anyway; an
-- assistant that acts for a person is answered nothing, as on the table.
create or replace function public.public_workspace_listing_v1()
returns table (workspace_id uuid, name text, search_text text, document jsonb, updated_at timestamptz)
language sql stable security definer set search_path = '' as $fn$
  select c.workspace_id, c.name, c.search_text, c.document, c.updated_at
    from public.public_workspace_cards c
    join public.workspaces w on w.id = c.workspace_id
   where not public.mcp_is_delegated()
     and not (w.environment = 'dev' and exists (
           select 1 from public.workspaces r
             join public.public_workspace_cards rc on rc.workspace_id = r.id
            where r.pair_id = w.pair_id and r.id <> w.id and r.environment <> 'dev'))
$fn$;
revoke execute on function public.public_workspace_listing_v1() from public, anon;
grant execute on function public.public_workspace_listing_v1() to anon, authenticated;

-- The descriptor (renderPublicNetworkDescriptorSql), now with the list
-- restates 1151
create or replace function public.public_network_descriptor()
returns jsonb
language sql
stable
set search_path = public
as $descriptor$
  select $json${"protocol":"deskilo.public-network","protocol_versions":[1],"capabilities":["kind_filter","operation_header","profile_facets"],"operations":[{"id":"network.descriptor.read","versions":[1],"requires":[]},{"id":"directory.sources.list","versions":[1],"requires":[]},{"id":"directory.workspaces.search","versions":[1],"requires":[]},{"id":"directory.workspaces.detail","versions":[1],"requires":[]},{"id":"directory.workspaces.listed","versions":[1],"requires":[]},{"id":"directory.availability.read","versions":[1],"requires":[],"limits":{"max_interval_days":31,"answer_ttl_seconds":300,"reads_per_minute":20,"business_reads_per_minute":600}},{"id":"directory.sources.register","versions":[1],"requires":[],"unlabelled":1},{"id":"workspace.profile.request","versions":[1],"requires":[],"unlabelled":1}]}$json$::jsonb
    || jsonb_build_object(
         'roles', to_jsonb(i.roles),
         'role_capabilities', coalesce((
           select jsonb_agg(c.capability order by c.ordinal)
             from (values (1, 'personal_home', 'personal@1'), (2, 'workspace_host', 'workspace@1')) as c (ordinal, role, capability)
            where c.role = any (i.roles)), '[]'::jsonb),
         'caller_address_header', i.caller_address_header)
    from public.installation_identity i
$descriptor$;
revoke execute on function public.public_network_descriptor() from public, anon;
grant execute on function public.public_network_descriptor() to anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1445);
