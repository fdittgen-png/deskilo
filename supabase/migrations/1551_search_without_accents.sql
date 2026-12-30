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
-- The clients of a teacher, in the order of the app: the twenty it cuts off are the last ones there. The body of today, which has
-- the patches of 1331 and 1406; the words that are compared and the two orders change.
-- restates 1228
CREATE OR REPLACE FUNCTION public.session_clients_core(p_workspace_id uuid, p_query text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_query text := btrim(coalesce(p_query, ''));
  v_me uuid;
  v_all boolean;
begin
  if char_length(v_query) < 2 then
    return '[]'::jsonb;
  end if;
  v_me := public.session_caller_member(p_workspace_id);
  -- who neither books for anyone nor sees the directory finds their own clients only
  v_all := public.session_books_for_anyone(p_workspace_id) or public.has_permission(p_workspace_id, 'viewDirectory');
  v_query := public.fold_for_search(v_query);
  return coalesce((
    select jsonb_agg(jsonb_build_object('member_id', c.id, 'name', c.name, 'last_with_me', c.last_with_me)
                     order by public.fold_for_search(c.name) collate "C", c.name collate "C", c.id)
      from (select m.id, n.name,
                   (select max(s.starts_at)
                      from public.session_bookings b
                      join public.sessions s on s.id = b.session_id
                      join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
                      join public.session_practitioners p on p.id = l.practitioner_id
                     where b.workspace_id = p_workspace_id and b.member_id = m.id and p.member_id = v_me
                       and s.starts_at < public.business_now(p_workspace_id) and b.state in ('booked', 'attended', 'no_show')) as last_with_me
              from public.members m
              cross join lateral (select public.session_person_name(m)
                                           as name) n
             where m.workspace_id = p_workspace_id and public.session_bookable(p_workspace_id, m.id) and strpos(public.fold_for_search(n.name), v_query) > 0
               and ((v_all and (m.status <> 'customer' or public.session_books_for_anyone(p_workspace_id)))
                    or public.session_client_is_mine(p_workspace_id, m.id))
             order by public.fold_for_search(n.name) collate "C", n.name collate "C", m.id
             limit 20) c), '[]'::jsonb);
end;
$function$;
revoke execute on function public.session_clients_core(uuid, text) from public, anon, authenticated;

-- The message directory of a person. The longest search is measured on what was typed.
-- The body of today, which has the patches of 0878 and 1332; the comparisons change, and its refusals have codes the app reads.
-- restates 0570: 11 of 138 lines change
CREATE OR REPLACE FUNCTION public.my_personal_message_directory_v1(p_section text, p_workspace_network_id text DEFAULT NULL::text, p_after_key text DEFAULT NULL::text, p_query text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_ref constant text := '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  c_uuid constant text := '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  v_me uuid;
  v_size int;
  v_longest int;
  v_query text := public.fold_for_search(btrim(coalesce(p_query, '')));
  v_like text;
  v_fresh boolean;
  v_status text := 'ready';
  v_rows jsonb;
  v_more boolean;
  v_key text;
begin
  perform public.mcp_require_native();
  v_me := auth.uid();
  if p_section is null or p_section not in ('workspaces', 'people', 'groups') then
    raise exception 'the section is workspaces, people or groups' using errcode = 'DKN02';
  end if;
  if (p_section = 'people') <> (p_workspace_network_id is not null) then
    raise exception 'people take one workspace reference, the other sections none'
      using errcode = 'DKN02';
  end if;
  if p_workspace_network_id is not null and p_workspace_network_id !~ c_ref then
    raise exception 'a workspace reference is installation:workspace' using errcode = 'DKN02';
  end if;
  if p_after_key is not null
     and p_after_key !~ (case when p_section = 'workspaces' then c_ref else c_uuid end) then
    raise exception 'the cursor does not belong to this section' using errcode = 'DKN02';
  end if;
  -- Resolved once, before the rows: a missing registry row raises here.
  v_size := (public.setting_value(null::uuid, 'personal.message_directory_page_size') #>> '{}')::int;
  v_longest := (public.setting_value(null::uuid, 'personal.message_directory_query_length') #>> '{}')::int;
  if length(btrim(coalesce(p_query, ''))) > v_longest then
    raise exception 'the search is longer than % characters', v_longest using errcode = 'DKN02';
  end if;
  v_like := '%' || replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_') || '%';

  if p_section = 'workspaces' then
    v_key := 'network_id';
    select coalesce(jsonb_agg(jsonb_build_object(
             'network_id', x.network_id,
             'installation_id', split_part(x.network_id, ':', 1),
             'workspace_id', split_part(x.network_id, ':', 2),
             'permitted_name', x.permitted_name,
             'environment', x.environment) order by x.network_id collate "C"), '[]'::jsonb)
      into v_rows
      from (select r.network_id, r.permitted_name, r.environment
              from public.personal_directory_relationships(v_me) r
             where r.fresh
               -- the test side of a business whose live side I share: the same people, listed once
               and not r.live_side_listed
               and (p_after_key is null or r.network_id collate "C" > p_after_key collate "C")
               and (v_query = '' or public.fold_for_search(coalesce(r.permitted_name, '')) like v_like escape '\')
             order by r.network_id collate "C"
             limit v_size + 1) x;
    select case when count(*) filter (where not r.fresh) = 0 then 'ready'
                when count(*) filter (where r.fresh) > 0 then 'partial'
                else 'unavailable' end
      into v_status
      from public.personal_directory_relationships(v_me) r;
  elsif p_section = 'people' then
    v_key := 'person_id';
    select bool_or(r.fresh) into v_fresh
      from public.personal_directory_relationships(v_me) r
     where r.network_id = p_workspace_network_id;
    if v_fresh is null then
      raise exception 'not a workspace of yours' using errcode = 'DKN01';
    end if;
    if not v_fresh then
      v_status := 'unavailable';
      v_rows := '[]'::jsonb;
    else
      select coalesce(jsonb_agg(jsonb_build_object(
               'person_id', y.id,
               'personal_home_id', public.installation_id(),
               'context_workspace_ref', p_workspace_network_id,
               'view', y.v - 'user_id') order by y.id), '[]'::jsonb)
        into v_rows
        from (select x.id, x.v
                from (select c.id, public.visible_account(c.id) as v
                        from (select m.user_id as id
                                from public.members m
                                join public.workspaces w on w.id = m.workspace_id
                               where w.network_id = p_workspace_network_id
                                 and m.status = 'active' and m.user_id is not null
                                 and public.feature_effective(w.id, 'membersDirectory')
                              union
                              select f.user_id
                                from public.membership_facts f
                               where f.network_id = p_workspace_network_id and f.status = 'active' and f.members_directory
                                 and public.membership_fact_in_force(f.user_id, f.network_id,
                                                                     array['active'])) c
                       where c.id <> v_me
                         and (p_after_key is null or c.id > p_after_key::uuid)) x
               where (x.v->>'can_message')::boolean
                 and (v_query = ''
                      or public.fold_for_search(coalesce(x.v->'identity'->>'name', '')) like v_like escape '\')
               order by x.id
               limit v_size + 1) y;
    end if;
  else
    v_key := 'group_id';
    select coalesce(jsonb_agg(jsonb_build_object(
             'group_id', x.id,
             'title', x.title,
             'announce_only', x.announce_only,
             'can_write', x.can_write) order by x.id), '[]'::jsonb)
      into v_rows
      from (select g.id, g.title, g.announce_only, (not g.announce_only or gm.is_admin) as can_write
              from public.account_groups g
              join public.account_group_members gm
                on gm.group_id = g.id and gm.user_id = v_me and gm.left_at is null
             where (p_after_key is null or g.id > p_after_key::uuid)
               and (v_query = '' or public.fold_for_search(g.title) like v_like escape '\')
             order by g.id
             limit v_size + 1) x;
  end if;

  v_more := jsonb_array_length(v_rows) > v_size;
  if v_more then
    v_rows := v_rows - v_size;
  end if;
  return jsonb_build_object(
    'schema_version', 1,
    'section', p_section,
    'items', v_rows,
    'next_key', case when v_more then v_rows->(v_size - 1)->>v_key end,
    'has_more', v_more,
    'relationship_status', v_status);
end;
$function$;
revoke execute on function public.my_personal_message_directory_v1(text, text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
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
