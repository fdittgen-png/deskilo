-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
--
-- A name is found whether it is typed with or without its accents, also where the server searches.
--
--   * fold_for_search(text) folds a text as foldForSearch of the app does: small letters, without accents, ß as ss, œ as oe,
--     æ as ae, þ as th. Both read the words of supabase/tests/database/search_without_accents.sql.
--   * The clients of a teacher, the message directory, the people to invite to a meeting and the accounts compare folded with
--     folded, letter by letter: a percent sign, an underscore and a backslash stand for themselves. Every other condition of
--     these searches is as it was: who may be found does not change. What is shown stays as it was written.
--   * A published card is searched in its words as written and in their fold. An app of before sends the words as typed and
--     finds what it found; the descriptor names folded_search, so that an app sends folded words only to a server that has them.

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- the same for a place told by a pattern
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text) returns text language plpgsql as $fn$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$fn$;
revoke execute on function pg_temp.anchor_replace(text, text, text), pg_temp.place_replace(text, text, text) from public, anon;

-- ── the fold ──────────────────────────────────────────────────────────
-- What a search compares. The capital letters stand in the table too: whether lower() knows them follows the collation of the
-- database. It costs little beside the checks of who may be found, so that a search still looks at the name first.
create function public.fold_for_search(p_text text) returns text
language plpgsql immutable strict parallel safe cost 5 set search_path = '' as $fn$
declare
  v_small text;
  v_folded text;
begin
  -- most texts hold plain letters only: there is nothing to fold
  if octet_length(p_text) = char_length(p_text) then return lower(p_text collate "C"); end if;
  v_small := translate(lower(p_text), 'ĦĲĿŦ', 'ħĳŀŧ');
  v_folded := translate(v_small,
    'àáâãäåāăąÀÁÂÃÄÅĀĂĄ' || 'çćĉċčÇĆĈĊČ' || 'ðďđÐĎĐ' || 'èéêëēĕėęěÈÉÊËĒĔĖĘĚ' || 'ĝğġģĜĞĠĢ' || 'ĥĤ' || 'ìíîïĩīĭįıÌÍÎÏĨĪĬĮİ'
      || 'ĵĴ' || 'ķĶ' || 'ĺļľłĹĻĽŁ' || 'ñńņňŉŋÑŃŅŇŊ' || 'òóôõöøōŏőÒÓÔÕÖØŌŎŐ' || 'ŕŗřŔŖŘ' || 'śŝşšŚŜŞŠ' || 'ţťŢŤ'
      || 'ùúûüũūŭůűųÙÚÛÜŨŪŬŮŰŲ' || 'ŵŴ' || 'ýÿŷÝŸŶ' || 'źżžŹŻŽ',
    repeat('a', 18) || repeat('c', 10) || repeat('d', 6) || repeat('e', 18) || repeat('g', 8) || repeat('h', 2) || repeat('i', 18)
      || repeat('j', 2) || repeat('k', 2) || repeat('l', 8) || repeat('n', 11) || repeat('o', 18) || repeat('r', 6)
      || repeat('s', 8) || repeat('t', 4) || repeat('u', 20) || repeat('w', 2) || repeat('y', 6) || repeat('z', 6));
  v_folded := replace(replace(v_folded, 'ß', 'ss'), 'ẞ', 'ss');
  v_folded := replace(replace(v_folded, 'æ', 'ae'), 'Æ', 'ae');
  v_folded := replace(replace(v_folded, 'œ', 'oe'), 'Œ', 'oe');
  v_folded := replace(replace(v_folded, 'þ', 'th'), 'Þ', 'th');
  -- an accent mark that stands apart from its letter, as some computers and files write é
  v_folded := regexp_replace(v_folded, '[\u0300-\u036F]', '', 'g');
  -- accent marks alone stay: an empty search would find everything
  return coalesce(nullif(v_folded, ''), v_small);
end;
$fn$;
-- only the searches below call it, with the rights of their owner
revoke execute on function public.fold_for_search(text) from public, anon, authenticated;

-- ── the four searches ─────────────────────────────────────────────────
do $patch$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.session_clients_core(uuid, text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $a$  v_query := replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_');$a$,
    $b$  v_query := public.fold_for_search(v_query);$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$n.name ilike '%' || v_query || '%'$a$,
    $b$strpos(public.fold_for_search(n.name), v_query) > 0$b$);
  -- in the order of the app, which cuts nothing off that the app would show first
  v_def := pg_temp.anchor_replace(v_def, 'order by lower(c.name), c.id)',
    'order by public.fold_for_search(c.name) collate "C", c.name collate "C", c.id)');
  v_def := pg_temp.anchor_replace(v_def, 'order by lower(n.name), m.id',
    'order by public.fold_for_search(n.name) collate "C", n.name collate "C", m.id');
  if v_def is null then raise exception 'session_clients_core is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;

  v_def := pg_get_functiondef('public.my_personal_message_directory_v1(text, text, text, text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $a$v_query text := lower(btrim(coalesce(p_query, '')));$a$,
    $b$v_query text := public.fold_for_search(btrim(coalesce(p_query, '')));$b$);
  v_def := pg_temp.anchor_replace(v_def, 'if length(v_query) > v_longest then',
    $b$if length(btrim(coalesce(p_query, ''))) > v_longest then$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$lower(coalesce(r.permitted_name, '')) like$a$,
    $b$public.fold_for_search(coalesce(r.permitted_name, '')) like$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$lower(coalesce(x.v->'identity'->>'name', '')) like$a$,
    $b$public.fold_for_search(coalesce(x.v->'identity'->>'name', '')) like$b$);
  v_def := pg_temp.anchor_replace(v_def, 'lower(g.title) like', 'public.fold_for_search(g.title) like');
  if v_def is null then raise exception 'my_personal_message_directory_v1 is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;

  v_def := pg_get_functiondef('public.me_meeting_invitable_v1(text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $a$strpos(lower(public.me_meeting_name(b.user_id)), lower(coalesce(btrim(p_query), ''))) > 0$a$,
    $b$strpos(public.fold_for_search(public.me_meeting_name(b.user_id)), public.fold_for_search(coalesce(btrim(p_query), ''))) > 0$b$);
  v_def := pg_temp.anchor_replace(v_def, 'order by x.name, x.id)',
    'order by public.fold_for_search(x.name) collate "C", x.name collate "C", x.id)');
  v_def := pg_temp.anchor_replace(v_def, '     order by 2, 1',
    '     order by public.fold_for_search(public.me_meeting_name(b.user_id)) collate "C", public.me_meeting_name(b.user_id) collate "C", 1');
  if v_def is null then raise exception 'me_meeting_invitable_v1 is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.search_available_accounts(text, uuid)'::regprocedure),
    $p$position\s*\(\s*lower\(btrim\(p_query\)\)\s+in\s+lower\(p\.display_name\)\s*\)\s*>\s*0$p$,
    'position(public.fold_for_search(btrim(p_query)) in public.fold_for_search(p.display_name)) > 0');
  if v_def is null then raise exception 'search_available_accounts is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;
end
$patch$;

-- ── the published cards ───────────────────────────────────────────────
-- What a card is searched in: its words as written, then their fold on a line of its own, so that no search runs from one into
-- the other.
create function public.public_card_search_text(p_words text) returns text
language sql immutable set search_path = '' as $fn$
  select p_words || E'\n' || public.fold_for_search(p_words)
$fn$;
revoke execute on function public.public_card_search_text(text) from public, anon, authenticated;

do $patch$
declare
  v_def text := pg_get_functiondef('public.refresh_public_workspace_card(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$w.name || ' ' || coalesce(card ->> 'address', '')$a$,
    $b$public.public_card_search_text(w.name || ' ' || coalesce(card ->> 'address', '')$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$from jsonb_array_elements(coalesce(card -> 'services', '[]'::jsonb)) sv), ''),$a$,
    $b$from jsonb_array_elements(coalesce(card -> 'services', '[]'::jsonb)) sv), '')),$b$);
  if v_def is null then raise exception 'refresh_public_workspace_card is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;
end
$patch$;

-- The cards of before. Their date of change stays: what they say is the same.
update public.public_workspace_cards set search_text = public.public_card_search_text(search_text);

-- The descriptor (renderPublicNetworkDescriptorSql), now with folded_search.
-- restates 1440
create or replace function public.public_network_descriptor()
returns jsonb
language sql
stable
set search_path = public
as $descriptor$
  select $json${"protocol":"deskilo.public-network","protocol_versions":[1],"capabilities":["folded_search","kind_filter","operation_header","profile_facets"],"operations":[{"id":"network.descriptor.read","versions":[1],"requires":[]},{"id":"directory.sources.list","versions":[1],"requires":[]},{"id":"directory.workspaces.search","versions":[1],"requires":[]},{"id":"directory.workspaces.detail","versions":[1],"requires":[]},{"id":"directory.workspaces.listed","versions":[1],"requires":[]},{"id":"directory.availability.read","versions":[1],"requires":[],"limits":{"max_interval_days":31,"answer_ttl_seconds":300,"reads_per_minute":20,"business_reads_per_minute":600}},{"id":"directory.sources.register","versions":[1],"requires":[],"unlabelled":1},{"id":"workspace.profile.request","versions":[1],"requires":[],"unlabelled":1}]}$json$::jsonb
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

select public.set_deskilo_schema_version(1551);
