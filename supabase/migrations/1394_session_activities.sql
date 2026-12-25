-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (columns on the categories of services with empty defaults, four link tables, and the functions that read them restated;
--  a business that fills none of them is answered as before)
--
-- A business can give several activities, yoga beside languages. A category of its services can be one: it says which kind
-- of activity it is and can have words, booking rules, rooms and teachers of its own. What it leaves out stays the business's.
--   * service_categories: variant, words and the nine booking rules a service can have. service_category_rooms and
--     service_category_practitioners: no row means all of the business.
--   * service_category_save_v1 takes them. A field that is not sent is left; null or an empty list empties it. Inside words
--     and rules it is the same: what is not named stays, null takes it away. So an app that knows less loses nothing.
--   * The booking rules of a service: its own, then its activity's, then the business's.
--   * A room or a practitioner outside the activity is refused when a session is made or given another service, room or
--     practitioner (DKO02 room_activity, practitioner_activity). A session that is there is never asked again when it is
--     moved in time, called off or completed: narrowing an activity leaves what is planned as it is.
--   * An engagement can name rooms and hours of its own: none means all rooms and the practitioner's own hours. The hours
--     replace the practitioner's week for the services the engagement covers; dated exceptions, closures and time away
--     count in every case. A room outside it is refused at the same moments (DKO02 room_engagement), and so is choosing
--     such an engagement for a session that stands in another room.
--   * session_place_refusal is the one place that says whether a practitioner may give a service in a room, and
--     session_service_places the one that lists where and when on a day. Free times, placing, reassigning and the rule on
--     the sessions ask them.
-- An app of the last release names and orders the categories, saves practitioners and books as before.

-- ── a category that is an activity ─────────────────────────────────────
-- audience: all row readers (which kind of activity a category is, its words and its booking rules are as readable as the
-- services listed under it and their booking rules)
alter table public.service_categories
  add column if not exists variant text references public.session_variants (code),
  add column if not exists words jsonb not null default '{}'::jsonb check (jsonb_typeof(words) = 'object'),
  add column if not exists session_opens_days int check (session_opens_days between 0 and 365),
  add column if not exists session_closes_minutes int check (session_closes_minutes between 0 and 10080),
  add column if not exists session_cancel_hours int check (session_cancel_hours between 0 and 720),
  add column if not exists session_late_cost text check (session_late_cost in ('credit', 'nothing')),
  add column if not exists session_no_show_cost text check (session_no_show_cost in ('credit', 'nothing')),
  add column if not exists session_min_participants int check (session_min_participants between 0 and 1000),
  add column if not exists session_max_places int check (session_max_places between 0 and 100),
  add column if not exists session_waiting_list boolean,
  add column if not exists session_promote_until_minutes int check (session_promote_until_minutes between 0 and 10080);
alter table public.service_categories add constraint service_categories_workspace_id_id_key unique (workspace_id, id);
create index service_categories_variant on public.service_categories (variant) where variant is not null;
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that the table has new columns
alter function public.system_columns_stamp() cost 100;
comment on column public.service_categories.variant is 'Which kind of activity this category is; empty: a category like any other';
comment on column public.service_categories.words is 'The words of this activity by language and key, before those of its kind and of the business';
comment on column public.service_categories.session_opens_days is 'How many days ahead booking opens, for the services of this activity; empty: the rule of the business';
comment on column public.service_categories.session_closes_minutes is 'How many minutes before the start booking closes, for the services of this activity; empty: the rule of the business';
comment on column public.service_categories.session_cancel_hours is 'How many hours before the start a booking can still be cancelled in time, for the services of this activity; empty: the rule of the business';
comment on column public.service_categories.session_late_cost is 'What a late cancellation costs, for the services of this activity; empty: the rule of the business';
comment on column public.service_categories.session_no_show_cost is 'What not coming costs, for the services of this activity; empty: the rule of the business';
comment on column public.service_categories.session_min_participants is 'How many people a class needs to take place, for the services of this activity; empty: the rule of the business';
comment on column public.service_categories.session_max_places is 'How many places one person books, for the services of this activity; empty: the rule of the business';
comment on column public.service_categories.session_waiting_list is 'Whether a full class has a waiting list, for the services of this activity; empty: the rule of the business';
comment on column public.service_categories.session_promote_until_minutes is 'Until how many minutes before the start a place is passed on from the waiting list, for the services of this activity; empty: the rule of the business';

create table public.service_category_rooms (
  category_id uuid not null,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  room_id uuid not null,
  primary key (category_id, room_id),
  foreign key (workspace_id, category_id) references public.service_categories (workspace_id, id) on delete cascade,
  foreign key (workspace_id, room_id) references public.session_rooms (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('service_category_rooms');
create index service_category_rooms_room on public.service_category_rooms (workspace_id, room_id);
create trigger service_category_rooms_rules before insert or update or delete
  on public.service_category_rooms for each row execute function public.session_model_rules();
select public.ensure_table_guards('public.service_category_rooms', null, null);
comment on table public.service_category_rooms is 'The rooms an activity takes place in; an activity without a row takes every room of the business. Written by service_category_save_v1 only.';
comment on column public.service_category_rooms.category_id is 'The category of services that is the activity';
comment on column public.service_category_rooms.room_id is 'One of its rooms';

create table public.service_category_practitioners (
  category_id uuid not null,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  practitioner_id uuid not null,
  primary key (category_id, practitioner_id),
  foreign key (workspace_id, category_id) references public.service_categories (workspace_id, id) on delete cascade,
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('service_category_practitioners');
create index service_category_practitioners_practitioner on public.service_category_practitioners (workspace_id, practitioner_id);
create trigger service_category_practitioners_rules before insert or update or delete
  on public.service_category_practitioners for each row execute function public.session_model_rules();
select public.ensure_table_guards('public.service_category_practitioners', null, null);
comment on table public.service_category_practitioners is 'Who teaches in an activity; an activity without a row is given by everybody who gives its services. Written by service_category_save_v1 only.';
comment on column public.service_category_practitioners.category_id is 'The category of services that is the activity';
comment on column public.service_category_practitioners.practitioner_id is 'One of its teachers';

-- ── saving it ─────────────────────────────────────────────────────────
-- The booking rules a category has of its own, by the keys of session_booking_rules; null: the business's.
create or replace function public.service_category_rules(p_row public.service_categories)
returns jsonb language sql immutable set search_path = public as $fn$
  select jsonb_build_object(
    'opens_days', p_row.session_opens_days,
    'closes_minutes', p_row.session_closes_minutes,
    'cancel_hours', p_row.session_cancel_hours,
    'late_cost', p_row.session_late_cost,
    'no_show_cost', p_row.session_no_show_cost,
    'min_participants', p_row.session_min_participants,
    'max_places', p_row.session_max_places,
    'waiting_list', p_row.session_waiting_list,
    'promote_until_minutes', p_row.session_promote_until_minutes)
$fn$;
revoke execute on function public.service_category_rules(public.service_categories) from public, anon, authenticated;
comment on function public.service_category_rules(public.service_categories) is 'The booking rules a category has of its own, by the keys of session_booking_rules; null: the rule of the business';

-- Category [p_row] with the kind, the words and the rules [p_category] names; a field that is not sent stays, and so does a
-- word or a rule inside one. Refuses what the category cannot be (DKX04).
create or replace function public.service_category_activity(p_row public.service_categories, p_category jsonb)
returns public.service_categories language plpgsql stable security definer set search_path = public as $fn$
declare
  v_row public.service_categories := p_row;
  v_variant text := p_category ->> 'variant';
  v_words jsonb := nullif(p_category -> 'words', 'null'::jsonb);
  v_rules jsonb := nullif(p_category -> 'rules', 'null'::jsonb);
begin
  if p_category ? 'variant' then
    -- a kind switched off later stays with the category that has it: its sheet sends it back unchanged
    if v_variant is distinct from p_row.variant and v_variant is not null
       and not exists (select 1 from public.session_variants v where v.code = v_variant and v.active) then
      raise exception 'this kind of activity is not offered' using errcode = 'DKX04', detail = 'variant_unknown';
    end if;
    v_row.variant := v_variant;
  end if;
  if p_category ? 'words' then
    if v_words is null then
      v_row.words := '{}'::jsonb;
    else
      if jsonb_typeof(v_words) <> 'object' or jsonb_path_exists(v_words, 'strict $.* ? (@.type() != "object")') then
        raise exception 'the words of an activity stand by language and key' using errcode = 'DKX04', detail = 'words_malformed';
      end if;
      if exists (
           select 1 from jsonb_each(v_words) l(locale, words)
             left join lateral jsonb_each_text(l.words) w(key, word) on true
             left join public.lexicon_allowed_keys() k on k.key = w.key and starts_with(k.key, 'session')
            where l.locale not in ('en', 'fr', 'de', 'es', 'it')
               or (w.key is not null and k.key is null)
               or jsonb_typeof(l.words -> w.key) not in ('string', 'null')
               or btrim(w.word) = '' or char_length(w.word) > 120
               or (w.word is not null and k.placeholders is distinct from
                     (select coalesce(array_agg(distinct m[1] order by m[1]), '{}'::text[]) from regexp_matches(w.word, '\{(\w+)\}', 'g') m))) then
        raise exception 'a word of an activity is one of the words of the sessions' using errcode = 'DKX04', detail = 'words_malformed';
      end if;
      select coalesce(jsonb_object_agg(x.locale, x.words), '{}'::jsonb) into v_row.words
        from (select l.locale, jsonb_strip_nulls(coalesce(p_row.words -> l.locale, '{}'::jsonb) || coalesce(v_words -> l.locale, '{}'::jsonb)) as words
                from unnest(array['en', 'fr', 'de', 'es', 'it']) l(locale)) x
       where x.words <> '{}'::jsonb;
    end if;
  end if;
  if p_category ? 'rules' then
    if v_rules is null then
      -- every rule named and empty
      select jsonb_object_agg(k, null) into v_rules from jsonb_object_keys(public.service_category_rules(p_row)) k;
    end if;
    if jsonb_typeof(v_rules) <> 'object' then
      raise exception 'the booking rules of an activity stand by key' using errcode = 'DKX04', detail = 'rules_malformed';
    end if;
    if exists (
         select 1 from jsonb_each(v_rules) r(key, value)
          where not public.service_category_rules(p_row) ? r.key
             or jsonb_typeof(r.value) not in ('null', case when r.key in ('late_cost', 'no_show_cost') then 'string'
                                                           when r.key = 'waiting_list' then 'boolean' else 'number' end)
             or (jsonb_typeof(r.value) = 'number' and r.value::text !~ '^[0-9]{1,6}$')) then
      raise exception 'a booking rule of an activity is one a service can have' using errcode = 'DKX04', detail = 'rules_malformed';
    end if;
    select x.* into v_row
      from jsonb_populate_record(v_row, (select coalesce(jsonb_object_agg('session_' || r.key, r.value), '{}'::jsonb)
                                           from jsonb_each(v_rules) r(key, value))) x;
  end if;
  return v_row;
end;
$fn$;
revoke execute on function public.service_category_activity(public.service_categories, jsonb) from public, anon, authenticated;
comment on function public.service_category_activity(public.service_categories, jsonb) is 'A category with the kind of activity, the words and the booking rules a save names, checked; what is not named stays';

-- The identities a list of a request names, each once: none for null, null for anything that is not such a list.
create or replace function public.session_id_list(p_list jsonb)
returns uuid[] language sql immutable set search_path = public as $fn$
  select case
    when p_list is null or p_list = 'null'::jsonb then '{}'::uuid[]
    when jsonb_typeof(p_list) <> 'array'
      or jsonb_path_exists(p_list, 'strict $[*] ? (@.type() != "string" || !(@ like_regex "^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$" flag "i"))') then null
    else array(select distinct x::uuid from jsonb_array_elements_text(p_list) x)
  end
$fn$;
revoke execute on function public.session_id_list(jsonb) from public, anon, authenticated;
comment on function public.session_id_list(jsonb) is 'The identities a list of a request names, each once; null for anything that is not a list of identities';

-- Writes the rooms and the teachers of category [p_row] that [p_category] names, whole; a list that is not sent stays. One
-- that is retired stays where it stands already and is not added.
create or replace function public.service_category_links(p_row public.service_categories, p_category jsonb)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_ids uuid[];
begin
  if p_category ? 'room_ids' then
    v_ids := public.session_id_list(p_category -> 'room_ids');
    if v_ids is null or exists (
         select 1 from unnest(v_ids) i
          where not exists (select 1 from public.session_rooms r
                             where r.workspace_id = p_row.workspace_id and r.id = i
                               and (r.retired_at is null
                                    or exists (select 1 from public.service_category_rooms x where x.category_id = p_row.id and x.room_id = i)))) then
      raise exception 'a room of an activity is one of the business' using errcode = 'DKX04', detail = 'room_unknown';
    end if;
    delete from public.service_category_rooms x where x.category_id = p_row.id and not x.room_id = any (v_ids);
    insert into public.service_category_rooms (workspace_id, category_id, room_id)
    select p_row.workspace_id, p_row.id, i from unnest(v_ids) i on conflict do nothing;
  end if;
  if p_category ? 'practitioner_ids' then
    v_ids := public.session_id_list(p_category -> 'practitioner_ids');
    if v_ids is null or exists (
         select 1 from unnest(v_ids) i
          where not exists (select 1 from public.session_practitioners p
                             where p.workspace_id = p_row.workspace_id and p.id = i
                               and (p.retired_at is null
                                    or exists (select 1 from public.service_category_practitioners x
                                                where x.category_id = p_row.id and x.practitioner_id = i)))) then
      raise exception 'a teacher of an activity is a practitioner of the business' using errcode = 'DKX04', detail = 'practitioner_unknown';
    end if;
    delete from public.service_category_practitioners x where x.category_id = p_row.id and not x.practitioner_id = any (v_ids);
    insert into public.service_category_practitioners (workspace_id, category_id, practitioner_id)
    select p_row.workspace_id, p_row.id, i from unnest(v_ids) i on conflict do nothing;
  end if;
end;
$fn$;
revoke execute on function public.service_category_links(public.service_categories, jsonb) from public, anon, authenticated;
comment on function public.service_category_links(public.service_categories, jsonb) is 'Writes the rooms and the teachers of an activity a save names; a list that is not sent stays';

-- Creates or edits a category: its name, its place in the order, and what makes it an activity.
-- restates 1018: 45 of 90 lines change
create or replace function public.service_category_save_v1(p_workspace_id uuid, p_request_id uuid, p_category jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_row public.service_categories;
  v_label text;
  v_order int;
  v_constraint text;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'serviceCategories', 'not allowed to maintain the service categories', 'the service categories are off');
  if p_category is null or jsonb_typeof(p_category) <> 'object' then
    raise exception 'a service category is an object' using errcode = 'DKX04', detail = 'category_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_category::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'service_category_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_category ->> 'id', '') is not null then
    select * into v_row from public.service_categories where id = (p_category ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'service_category_unknown' using errcode = 'DKX04', detail = 'service_category_unknown';
    end if;
  end if;
  v_label := case when p_category ? 'label' then btrim(coalesce(p_category ->> 'label', '')) else coalesce(v_row.label, '') end;
  v_order := coalesce((p_category ->> 'sort_order')::int, v_row.sort_order, 1000);
  if char_length(v_label) > 40 then
    raise exception 'the name of a service category is at most 40 characters' using errcode = 'DKX04', detail = 'label_too_long';
  end if;
  if v_label = '' and not coalesce(v_row.built_in, false) then
    raise exception 'a service category has a name' using errcode = 'DKX04', detail = 'label_required';
  end if;
  if v_label <> '' and exists (
       select 1 from public.service_categories c
        where c.workspace_id = p_workspace_id and c.retired_at is null and lower(btrim(c.label)) = lower(v_label)
          and c.id is distinct from v_row.id) then
    raise exception 'another active service category has this name' using errcode = 'DKX04', detail = 'label_taken';
  end if;
  if p_category ?| array['variant', 'words', 'rules', 'room_ids', 'practitioner_ids'] then
    if not public.feature_effective(p_workspace_id, 'sessions') then
      raise exception 'an activity is of a business that gives sessions' using errcode = 'DKX04', detail = 'sessions_off';
    end if;
    v_row := public.service_category_activity(v_row, p_category);
  end if;
  begin
    if v_row.id is null then
      insert into public.service_categories (workspace_id, code, label, sort_order, variant, words, session_opens_days, session_closes_minutes, session_cancel_hours,
                                             session_late_cost, session_no_show_cost, session_min_participants,
                                             session_max_places, session_waiting_list, session_promote_until_minutes)
      values (p_workspace_id, 'c_' || replace(left(gen_random_uuid()::text, 8), '-', ''), v_label, v_order, v_row.variant,
              coalesce(v_row.words, '{}'::jsonb), v_row.session_opens_days, v_row.session_closes_minutes, v_row.session_cancel_hours,
              v_row.session_late_cost, v_row.session_no_show_cost, v_row.session_min_participants,
              v_row.session_max_places, v_row.session_waiting_list, v_row.session_promote_until_minutes)
      returning * into v_row;
    else
      update public.service_categories
         set label = v_label, sort_order = v_order, variant = v_row.variant, words = v_row.words,
             session_opens_days = v_row.session_opens_days,
             session_closes_minutes = v_row.session_closes_minutes,
             session_cancel_hours = v_row.session_cancel_hours,
             session_late_cost = v_row.session_late_cost,
             session_no_show_cost = v_row.session_no_show_cost,
             session_min_participants = v_row.session_min_participants,
             session_max_places = v_row.session_max_places,
             session_waiting_list = v_row.session_waiting_list,
             session_promote_until_minutes = v_row.session_promote_until_minutes
       where id = v_row.id returning * into v_row;
    end if;
  exception when check_violation then
    -- the bounds of a rule stand once, on its column
    get stacked diagnostics v_constraint = constraint_name;
    if v_constraint like 'service_categories_session_%' then
      raise exception 'a booking rule is out of its bounds' using errcode = 'DKX04', detail = 'rules_malformed';
    end if;
    raise;
  end;
  perform public.service_category_links(v_row, p_category);
  v_out := jsonb_build_object('id', v_row.id, 'code', v_row.code, 'label', v_row.label, 'sort_order', v_row.sort_order,
                              'built_in', v_row.built_in, 'retired', v_row.retired_at is not null,
                              'variant', v_row.variant, 'words', v_row.words, 'rules', public.service_category_rules(v_row),
                              'room_ids', (select coalesce(jsonb_agg(x.room_id order by x.room_id), '[]'::jsonb)
                                             from public.service_category_rooms x where x.category_id = v_row.id),
                              'practitioner_ids', (select coalesce(jsonb_agg(x.practitioner_id order by x.practitioner_id), '[]'::jsonb)
                                                     from public.service_category_practitioners x where x.category_id = v_row.id));
  return public.request_finish(p_workspace_id, p_request_id, 'service_category_save', v_digest, v_out);
end;
$fn$;
revoke execute on function public.service_category_save_v1(uuid, uuid, jsonb) from public, anon;
comment on function public.service_category_save_v1(uuid, uuid, jsonb) is 'Creates or edits a category of services: its name, its place in the order and, for an activity, its kind, words, booking rules, rooms and teachers; a field that is not sent stays';

-- ── the booking rules: the service, its activity, the business ─────────
-- restates 1153
create or replace function public.session_booking_rules(p_workspace_id uuid, p_service_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'opens_days', coalesce(s.session_opens_days, c.session_opens_days, (public.session_rule_setting(p_workspace_id, 'sessions.booking_opens_days') #>> '{}')::int),
    'closes_minutes', coalesce(s.session_closes_minutes, c.session_closes_minutes, (public.session_rule_setting(p_workspace_id, 'sessions.booking_closes_minutes') #>> '{}')::int),
    'cancel_hours', coalesce(s.session_cancel_hours, c.session_cancel_hours, (public.session_rule_setting(p_workspace_id, 'sessions.cancel_deadline_hours') #>> '{}')::int),
    'late_cost', coalesce(s.session_late_cost, c.session_late_cost, public.session_rule_setting(p_workspace_id, 'sessions.late_cancel_cost') #>> '{}'),
    'no_show_cost', coalesce(s.session_no_show_cost, c.session_no_show_cost, public.session_rule_setting(p_workspace_id, 'sessions.no_show_cost') #>> '{}'),
    'min_participants', coalesce(s.session_min_participants, c.session_min_participants, (public.session_rule_setting(p_workspace_id, 'sessions.min_participants') #>> '{}')::int),
    'min_check_hours', (public.session_rule_setting(p_workspace_id, 'sessions.min_participants_check_hours') #>> '{}')::int,
    'max_places', coalesce(s.session_max_places, c.session_max_places, (public.session_rule_setting(p_workspace_id, 'sessions.max_places_per_person') #>> '{}')::int),
    'waiting_list', coalesce(s.session_waiting_list, c.session_waiting_list, (public.session_rule_setting(p_workspace_id, 'sessions.waiting_list') #>> '{}')::boolean),
    'promote_until_minutes', coalesce(s.session_promote_until_minutes, c.session_promote_until_minutes, (public.session_rule_setting(p_workspace_id, 'sessions.waiting_promote_until_minutes') #>> '{}')::int),
    'offer_hold_minutes', (public.session_rule_setting(p_workspace_id, 'sessions.offer_hold_minutes') #>> '{}')::int)
  from public.services s
  left join public.service_categories c on c.workspace_id = s.workspace_id and c.id = s.category_id
 where s.workspace_id = p_workspace_id and s.id = p_service_id
$fn$;
revoke execute on function public.session_booking_rules(uuid, uuid) from public, anon, authenticated;
comment on function public.session_booking_rules(uuid, uuid) is 'The rules a session of a service is booked under: each is the service''s own, else its activity''s, else the business''s';

-- ── an engagement's rooms and hours ───────────────────────────────────
create table public.session_practitioner_engagement_rooms (
  engagement_id uuid not null,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  room_id uuid not null,
  primary key (engagement_id, room_id),
  foreign key (workspace_id, engagement_id) references public.session_practitioner_engagements (workspace_id, id) on delete cascade,
  foreign key (workspace_id, room_id) references public.session_rooms (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('session_practitioner_engagement_rooms');
create index session_practitioner_engagement_rooms_room on public.session_practitioner_engagement_rooms (workspace_id, room_id);
create trigger session_practitioner_engagement_rooms_rules before insert or update or delete
  on public.session_practitioner_engagement_rooms for each row execute function public.session_model_rules();
select public.ensure_table_guards('public.session_practitioner_engagement_rooms', array['manageServices'],
                                  array['manageServices']);
comment on table public.session_practitioner_engagement_rooms is 'The rooms an engagement of a practitioner is for; an engagement without a row is for every room';
comment on column public.session_practitioner_engagement_rooms.engagement_id is 'The engagement';
comment on column public.session_practitioner_engagement_rooms.room_id is 'One of its rooms';

create table public.session_practitioner_engagement_hours (
  engagement_id uuid not null,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  weekday int not null check (weekday between 1 and 7),
  starts time not null,
  ends time not null,
  primary key (engagement_id, weekday, starts, ends),
  check (starts < ends),
  foreign key (workspace_id, engagement_id) references public.session_practitioner_engagements (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('session_practitioner_engagement_hours');
create trigger session_practitioner_engagement_hours_rules before insert or update or delete
  on public.session_practitioner_engagement_hours for each row execute function public.session_model_rules();
select public.ensure_table_guards('public.session_practitioner_engagement_hours', array['manageServices'],
                                  array['manageServices']);
comment on table public.session_practitioner_engagement_hours is 'The week an engagement of a practitioner is for; an engagement without a row has the practitioner''s own week';
comment on column public.session_practitioner_engagement_hours.engagement_id is 'The engagement';
comment on column public.session_practitioner_engagement_hours.weekday is 'The day of the week, 1 for Monday to 7 for Sunday';
comment on column public.session_practitioner_engagement_hours.starts is 'From when on that day';
comment on column public.session_practitioner_engagement_hours.ends is 'Until when on that day';

-- ── when and where a practitioner gives a service ─────────────────────
-- When practitioner [p_practitioner_id] works on [p_day] for service [p_service_id], one row per engagement in force that
-- covers it: that engagement's own week where it names one, else the practitioner's. One row without an engagement where
-- none is in force or no service is named. The practitioner's dated exceptions, the closures and, unless [p_less_away] is
-- false, the time away count in every row.
create or replace function public.session_practitioner_ways(
  p_workspace_id uuid, p_practitioner_id uuid, p_service_id uuid, p_day date, p_less_away boolean default true)
returns table (engagement_id uuid, open_hours tstzmultirange) language plpgsql stable security definer set search_path = public as $fn$
declare
  v_zone text;
  v_engagements uuid[] := '{}';
  v_each tstzmultirange[] := '{}';
  v_all tstzmultirange := '{}';
  v_away tstzmultirange := '{}';
  v_open tstzmultirange;
  v_shut tstzmultirange;
  v_from timestamptz;
  v_to timestamptz;
  v_engagement uuid;
  v_own_week boolean;
  h record;
begin
  if exists (select 1 from public.closure_days c where c.workspace_id = p_workspace_id and c.day = p_day) then
    return;
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  if p_service_id is not null then
    v_engagements := public.session_engagements_in_force(p_workspace_id, p_practitioner_id, p_service_id, p_day);
  end if;
  if cardinality(v_engagements) = 0 then
    v_engagements := array[null::uuid];
  end if;
  foreach v_engagement in array v_engagements loop
    v_open := '{}';
    v_shut := '{}';
    v_own_week := exists (select 1 from public.session_practitioner_engagement_hours x where x.engagement_id = v_engagement);
    -- the weekly pattern and the dated exceptions; what is not available is taken out of what is
    for h in
      select x.starts, x.ends, x.available from public.session_practitioner_hours x
       where x.workspace_id = p_workspace_id and x.practitioner_id = p_practitioner_id
         and (x.on_date = p_day or (not v_own_week and x.weekday = extract(isodow from p_day)::int))
      union all
      select x.starts, x.ends, true from public.session_practitioner_engagement_hours x
       where x.engagement_id = v_engagement and x.weekday = extract(isodow from p_day)::int
    loop
      v_from := (public.session_wall_instant(p_day, h.starts, v_zone, 'earlier')).instant;
      v_to := (public.session_wall_instant(p_day, h.ends, v_zone, 'later')).instant;
      -- on the day the clocks go forward, hours that lie inside the skipped hour come out empty or reversed
      if v_from < v_to then
        if h.available then
          v_open := v_open + tstzmultirange(tstzrange(v_from, v_to, '[)'));
        else
          v_shut := v_shut + tstzmultirange(tstzrange(v_from, v_to, '[)'));
        end if;
      end if;
    end loop;
    v_each := array_append(v_each, v_open - v_shut);
    v_all := v_all + (v_open - v_shut);
  end loop;
  if p_less_away and not isempty(v_all) then
    -- the time away is asked once, from the first opening of the day to its last closing
    v_away := public.session_practitioner_away(p_workspace_id, p_practitioner_id, range_merge(v_all));
  end if;
  for i in 1 .. cardinality(v_engagements) loop
    engagement_id := v_engagements[i];
    open_hours := v_each[i] - v_away;
    return next;
  end loop;
end;
$fn$;
revoke execute on function public.session_practitioner_ways(uuid, uuid, uuid, date, boolean) from public, anon, authenticated;
comment on function public.session_practitioner_ways(uuid, uuid, uuid, date, boolean) is 'When a practitioner works on a day for a service, one row per engagement in force that covers it, or one without an engagement';

-- When practitioner [p_practitioner_id] works on [p_day]; with service [p_service_id], when for that service, under
-- whichever of the engagements that cover it.
-- restates 1342
drop function if exists public.session_practitioner_open(uuid, uuid, date, boolean);
create function public.session_practitioner_open(
  p_workspace_id uuid, p_practitioner_id uuid, p_day date, p_less_away boolean default true, p_service_id uuid default null)
returns tstzmultirange language sql stable security definer set search_path = public as $fn$
  select coalesce(range_agg(u.span), '{}'::tstzmultirange)
    from public.session_practitioner_ways(p_workspace_id, p_practitioner_id, p_service_id, p_day, p_less_away) w
         cross join lateral unnest(w.open_hours) as u(span)
$fn$;
revoke execute on function public.session_practitioner_open(uuid, uuid, date, boolean, uuid) from public, anon, authenticated;
comment on function public.session_practitioner_open(uuid, uuid, date, boolean, uuid) is 'When a practitioner works on a day, dated exceptions, closures and (unless told otherwise) time away taken out; with a service, under the engagements that cover it';

-- Whether practitioner [p_practitioner_id] works over the whole of a time; with service [p_service_id], for that service.
-- restates 1263
drop function if exists public.session_practitioner_works(uuid, uuid, timestamptz, timestamptz);
create function public.session_practitioner_works(p_workspace_id uuid, p_practitioner_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_service_id uuid default null)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
declare
  v_zone text;
begin
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  if v_zone is null or p_from is null or p_to is null or p_from >= p_to then
    return false;
  end if;
  return public.session_practitioner_open(p_workspace_id, p_practitioner_id, (p_from at time zone v_zone)::date, true, p_service_id)
         @> tstzrange(p_from, p_to, '[)');
end;
$fn$;
revoke execute on function public.session_practitioner_works(uuid, uuid, timestamptz, timestamptz, uuid) from public, anon, authenticated;
comment on function public.session_practitioner_works(uuid, uuid, timestamptz, timestamptz, uuid) is 'Whether a practitioner works over the whole of a time; with a service, for that service';

-- Whether engagement [p_engagement_id] is for room [p_room_id]: it names the room, or names none and is for all of them.
create or replace function public.session_engagement_takes_room(p_engagement_id uuid, p_room_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select not exists (select 1 from public.session_practitioner_engagement_rooms x where x.engagement_id = p_engagement_id)
      or exists (select 1 from public.session_practitioner_engagement_rooms x
                  where x.engagement_id = p_engagement_id and x.room_id = p_room_id)
$fn$;
revoke execute on function public.session_engagement_takes_room(uuid, uuid) from public, anon, authenticated;
comment on function public.session_engagement_takes_room(uuid, uuid) is 'Whether an engagement is for a room: it names the room, or names none and is for all of them';

-- Why practitioner [p_practitioner_id] does not give service [p_service_id] in room [p_room_id], or null when they may: the
-- teachers of the service's activity, its rooms, and the rooms of the engagements [p_engagements], of which one that allows
-- the room is enough. No room asks for the practitioner alone, no engagement for the activity alone. The only place that
-- says it: whoever offers, places, reassigns or checks a session asks here.
create or replace function public.session_place_refusal(
  p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid, p_room_id uuid default null, p_engagements uuid[] default null)
returns text language sql stable security definer set search_path = public as $fn$
  select case
    when exists (select 1 from public.service_category_practitioners x where x.category_id = s.category_id)
     and not exists (select 1 from public.service_category_practitioners x
                      where x.category_id = s.category_id and x.practitioner_id = p_practitioner_id) then 'practitioner_activity'
    when p_room_id is null then null
    when exists (select 1 from public.service_category_rooms x where x.category_id = s.category_id)
     and not exists (select 1 from public.service_category_rooms x
                      where x.category_id = s.category_id and x.room_id = p_room_id) then 'room_activity'
    when cardinality(p_engagements) > 0
     and not exists (select 1 from unnest(p_engagements) e where public.session_engagement_takes_room(e, p_room_id)) then 'room_engagement'
  end
    from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id
$fn$;
revoke execute on function public.session_place_refusal(uuid, uuid, uuid, uuid, uuid[]) from public, anon, authenticated;
comment on function public.session_place_refusal(uuid, uuid, uuid, uuid, uuid[]) is 'Why a practitioner does not give a service in a room (practitioner_activity, room_activity, room_engagement), or null when they may';

-- Where and when practitioner [p_practitioner_id] can give service [p_service_id] on [p_day], one row per engagement and
-- room: the rooms in use of the service's kind that its activity and the engagement allow, or one row without a room for
-- a service given online. What is taken already is not looked at.
create or replace function public.session_service_places(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid, p_day date)
returns table (engagement_id uuid, open_hours tstzmultirange, room_id uuid, room_name text)
language sql stable security definer set search_path = public as $fn$
  select w.engagement_id, w.open_hours, r.id, r.name
    from public.services s
         cross join lateral public.session_practitioner_ways(p_workspace_id, p_practitioner_id, s.id, p_day) w
         left join public.session_rooms r on r.workspace_id = s.workspace_id and r.retired_at is null
               and coalesce(s.delivery, 'on_site') <> 'online'
               and (s.room_kind is null or lower(btrim(r.kind)) = lower(btrim(s.room_kind)))
   where s.workspace_id = p_workspace_id and s.id = p_service_id and not isempty(w.open_hours)
     and (r.id is not null or s.delivery = 'online')
     and public.session_place_refusal(p_workspace_id, s.id, p_practitioner_id, r.id,
           case when w.engagement_id is not null then array[w.engagement_id] end) is null
$fn$;
revoke execute on function public.session_service_places(uuid, uuid, uuid, date) from public, anon, authenticated;
comment on function public.session_service_places(uuid, uuid, uuid, date) is 'Where and when a practitioner can give a service on a day, one row per engagement and room it allows';

-- ── choosing a place: free times, an appointment, a reassignment ──────
-- The start times on [p_day] at which a service can still be given, by whom.
-- restates 1263
create or replace function public.session_free_times_core(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid, p_day date)
returns TABLE(practitioner_id uuid, starts_at timestamp with time zone, ends_at timestamp with time zone, rank integer) language plpgsql stable security definer set search_path = public as $fn$
declare
  v_t record;
  v_zone text;
  v_rules jsonb;
  v_earliest timestamptz;
  v_latest timestamptz;
  v_rank int := 0;
  p record;
  v_open tstzmultirange;
  v_opens tstzmultirange[];
  v_rooms uuid[];
  v_span tstzrange;
  v_wall timestamp;
  w record;
  v_end timestamptz;
  v_occ tstzrange;
begin
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  if v_t.duration_minutes is null or p_day is null then
    return;
  end if;
  select w0.timezone into v_zone from public.workspaces w0 where w0.id = p_workspace_id;
  v_rules := public.session_booking_rules(p_workspace_id, p_service_id);
  v_earliest := now() + make_interval(mins => (v_rules ->> 'closes_minutes')::int);
  v_latest := now() + make_interval(days => (v_rules ->> 'opens_days')::int);
  for p in
    select sp.id
      from public.session_practitioners sp
      join public.session_practitioner_services ps on ps.practitioner_id = sp.id and ps.service_id = p_service_id
     where sp.workspace_id = p_workspace_id and sp.retired_at is null
       and (p_practitioner_id is null or sp.id = p_practitioner_id)
     order by lower(sp.display_name), sp.id
  loop
    v_rank := v_rank + 1;
    -- where and when they can give it, by engagement and room: read once for the day, never per start time
    select array_agg(x.open_hours), array_agg(x.room_id) into v_opens, v_rooms
      from public.session_service_places(p_workspace_id, p_service_id, p.id, p_day) x;
    select range_agg(u.span) into v_open from unnest(v_opens) o(hours) cross join lateral unnest(o.hours) u(span);
    for v_span in select u from unnest(v_open) u order by lower(u) loop
      -- on the step from the span's start, in wall time: a skipped wall time is not offered, a repeated one once
      v_wall := lower(v_span) at time zone v_zone;
      loop
        select * into w from public.session_wall_instant(v_wall::date, v_wall::time, v_zone, 'earlier');
        v_end := w.instant + make_interval(mins => v_t.duration_minutes);
        exit when v_end > upper(v_span) or v_wall::date > p_day;
        if w.note is distinct from 'gap' and w.instant >= lower(v_span)
           and w.instant >= v_earliest and w.instant <= v_latest then
          v_occ := tstzrange(w.instant - make_interval(mins => v_t.buffer_before),
                             v_end + make_interval(mins => v_t.buffer_after), '[)');
          if not public.session_practitioner_taken(p_workspace_id, p.id, v_occ)
             -- one and the same engagement allows the hour and a room that is free (no room: given online)
             and exists (select 1 from (select distinct x.room_id from unnest(v_opens, v_rooms) x(hours, room_id)
                                         where x.hours @> tstzrange(w.instant, v_end, '[)')) r
                          where r.room_id is null
                             or not public.session_room_taken(p_workspace_id, r.room_id, v_occ, null, p.id,
                                                              tstzrange(w.instant, v_end, '[)'))) then
            practitioner_id := p.id;
            starts_at := w.instant;
            ends_at := v_end;
            rank := v_rank;
            return next;
          end if;
        end if;
        v_wall := v_wall + make_interval(mins => v_t.step);
      end loop;
    end loop;
  end loop;
end;
$fn$;
revoke execute on function public.session_free_times_core(uuid, uuid, uuid, date) from public, anon, authenticated;
comment on function public.session_free_times_core(uuid, uuid, uuid, date) is 'The start times on a day at which a service can still be given, by whom, in the order in which practitioners are offered';

-- Writes the session of an appointment at a free time, in the first room that takes it; null when none does.
-- restates 1196
create or replace function public.appointment_session_place(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid, p_starts_at timestamp with time zone)
returns sessions language plpgsql security definer set search_path = public as $fn$
declare
  v_t record;
  f record;
  r record;
  v_s public.sessions;
begin
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  for f in
    select x.practitioner_id, x.starts_at, x.ends_at
      from public.session_free_times_core(p_workspace_id, p_service_id, p_practitioner_id,
             (p_starts_at at time zone (select w.timezone from public.workspaces w where w.id = p_workspace_id))::date) x
     where x.starts_at = p_starts_at
     order by x.rank
  loop
    for r in
      select distinct x.room_id as id, x.room_name
        from public.session_service_places(p_workspace_id, p_service_id, f.practitioner_id,
               (p_starts_at at time zone (select w.timezone from public.workspaces w where w.id = p_workspace_id))::date) x
       where x.open_hours @> tstzrange(f.starts_at, f.ends_at, '[)')
       order by 2 nulls first, 1
    loop
      begin
        insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                                     buffer_before_minutes, buffer_after_minutes, occupied, capacity, origin, state)
        values (p_workspace_id, p_service_id, f.practitioner_id, r.id, f.starts_at, f.ends_at, v_t.buffer_before,
                v_t.buffer_after, tstzrange(f.starts_at, f.starts_at, '[)'), 1, 'appointment', 'scheduled')
        returning * into v_s;
        return v_s;
      exception when exclusion_violation or sqlstate 'DKO02' or sqlstate 'DKO15' then
        -- taken meanwhile (another booking committed first, or a place booking holds the room): the next one
        null;
      end;
    end loop;
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.appointment_session_place(uuid, uuid, uuid, timestamptz) from public, anon, authenticated;
comment on function public.appointment_session_place(uuid, uuid, uuid, timestamptz) is 'Writes the session of an appointment at a free time, in the first room that takes it; null when none does';

-- Gives an appointment another practitioner, and another room where one is named.
-- restates 1263: 17 of 97 lines change
create or replace function public.appointment_reassign_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_practitioner_id uuid, p_room_id uuid default NULL)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_s public.sessions;
  v_b public.session_bookings;
  v_service public.services;
  v_room uuid;
  v_constraint text;
  v_detail text;
begin
  -- the right first, before any replay: a person who lost it learns nothing from a request they sent before
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  if not public.session_books_for_anyone(p_workspace_id) then
    if public.has_permission(p_workspace_id, 'bookOwnAppointments') then
      perform public.refuse('DKO08', '{"reason": "own_only"}'::jsonb, 'only one''s own appointments are booked here');
    end if;
    perform public.refuse('DKN01', null, 'reassigning an appointment is not allowed');
  end if;
  if p_request_id is null or p_session_id is null or p_practitioner_id is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'a reassignment names its appointment and whom');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'reassign',
    md5(concat_ws('|', auth.uid(), p_session_id, p_practitioner_id, coalesce(p_room_id::text, 'kept'))));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id for update;
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.state in ('booked', 'held')
   order by b.created_datetime limit 1 for update;
  if v_s.id is null or v_s.origin <> 'appointment' or v_s.state not in ('scheduled', 'held_for_payment')
     or v_s.starts_at <= now() or v_b.id is null then
    perform public.refuse('DKO08', '{"reason": "not_movable"}'::jsonb, 'only an appointment still to come is reassigned');
  end if;
  select * into v_service from public.services s where s.workspace_id = p_workspace_id and s.id = v_s.service_id;
  if not exists (select 1 from public.session_practitioners sp
                   join public.session_practitioner_services ps on ps.practitioner_id = sp.id
                  where sp.workspace_id = p_workspace_id and sp.id = p_practitioner_id and sp.retired_at is null
                    and ps.service_id = v_s.service_id)
     or public.session_place_refusal(p_workspace_id, v_s.service_id, p_practitioner_id) is not null then
    perform public.refuse('DKO08', '{"reason": "not_delivered"}'::jsonb, 'this practitioner does not give this service');
  end if;
  -- the room named is one of the service's kind still in use; none named keeps the room the appointment has. Either is one
  -- of the service's activity
  v_room := coalesce(p_room_id, v_s.room_id);
  if (p_room_id is not null and not exists (
       select 1 from public.session_rooms r
        where r.workspace_id = p_workspace_id and r.id = p_room_id and r.retired_at is null
          and coalesce(v_service.delivery, 'on_site') <> 'online'
          and (v_service.room_kind is null or lower(btrim(r.kind)) = lower(btrim(v_service.room_kind)))))
     or public.session_place_refusal(p_workspace_id, v_s.service_id, p_practitioner_id, v_room) is not null then
    perform public.refuse('DKO08', '{"reason": "no_room"}'::jsonb, 'this room does not take this service');
  end if;
  -- the new practitioner works then and holds nothing else over the time, buffers included; the next free time is
  -- theirs alone, so the desk can offer it
  if not public.session_practitioner_works(p_workspace_id, p_practitioner_id, v_s.starts_at, v_s.ends_at, v_s.service_id)
     or public.session_practitioner_taken(p_workspace_id, p_practitioner_id, v_s.occupied, v_s.id) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'practitioner_busy',
      'next', public.session_next_free_times(p_workspace_id, v_s.service_id, p_practitioner_id, v_s.starts_at, 1)),
      'this practitioner is not free then');
  end if;
  -- one and the same engagement of theirs allows the hour and the room
  if v_room is not null and not exists (
       select 1 from public.session_practitioner_ways(p_workspace_id, p_practitioner_id, v_s.service_id,
                (v_s.starts_at at time zone (select w.timezone from public.workspaces w where w.id = p_workspace_id))::date) x
        where x.open_hours @> tstzrange(v_s.starts_at, v_s.ends_at, '[)')
          and public.session_place_refusal(p_workspace_id, v_s.service_id, p_practitioner_id, v_room,
                case when x.engagement_id is not null then array[x.engagement_id] end) is null) then
    perform public.refuse('DKO08', '{"reason": "no_room"}'::jsonb, 'this practitioner does not work in this room then');
  end if;
  -- one statement: the old practitioner (and room) are released only as the new ones are taken. A room is written
  -- only when it changes, so the shared-room guard reads only a room the appointment did not hold already.
  begin
    if v_room is distinct from v_s.room_id then
      update public.sessions set practitioner_id = p_practitioner_id, room_id = v_room where id = v_s.id
      returning * into v_s;
    else
      update public.sessions set practitioner_id = p_practitioner_id where id = v_s.id returning * into v_s;
    end if;
  exception when exclusion_violation or sqlstate 'DKO02' or sqlstate 'DKO15' then
    -- taken meanwhile: by another booking committed first, or by a booking of the room's place
    get stacked diagnostics v_constraint = constraint_name, v_detail = pg_exception_detail;
    if v_constraint = 'sessions_practitioner_free' or v_detail = 'practitioner_taken' then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'practitioner_busy',
        'next', public.session_next_free_times(p_workspace_id, v_s.service_id, p_practitioner_id, v_s.starts_at, 1)),
        'this practitioner is not free then');
    end if;
    perform public.refuse('DKO08', '{"reason": "no_room"}'::jsonb, 'no room of this kind is free then');
  end;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object(
    'session_id', v_s.id, 'booking_id', v_b.id, 'practitioner_id', v_s.practitioner_id, 'room_id', v_s.room_id,
    'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'replayed', false));
end;
$fn$;
revoke execute on function public.appointment_reassign_v1(uuid, uuid, uuid, uuid, uuid) from public, anon;
comment on function public.appointment_reassign_v1(uuid, uuid, uuid, uuid, uuid) is 'Gives an appointment still to come another practitioner who gives its service and is free then, and another room where one is named';

-- The services an appointment can be booked for on behalf of a client, each with who gives it.
-- restates 1199
create or replace function public.session_book_for_client_options_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_any boolean;
  v_me uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  v_any := public.session_books_for_anyone(p_workspace_id);
  if not v_any and not public.has_permission(p_workspace_id, 'bookOwnAppointments') then
    perform public.refuse('DKN01', null, 'booking for a client is not allowed');
  end if;
  v_me := public.session_caller_member(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'duration_minutes', x.duration_minutes,
                                        'practitioners', x.practitioners) order by lower(x.name), x.id)
      from (select sv.id, sv.name, sv.duration_minutes,
                   (select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.display_name)
                                     order by lower(p.display_name), p.id)
                      from public.session_practitioners p
                      join public.session_practitioner_services ps on ps.practitioner_id = p.id and ps.service_id = sv.id
                     where p.workspace_id = p_workspace_id and p.retired_at is null
                       and (v_any or p.member_id = v_me)
                       and public.session_place_refusal(p_workspace_id, sv.id, p.id) is null) as practitioners
              from public.services sv
             where sv.workspace_id = p_workspace_id and sv.offered_as = 'appointment' and sv.active
               and sv.duration_minutes is not null) x
     where x.practitioners is not null), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_book_for_client_options_v1(uuid) from public, anon;
comment on function public.session_book_for_client_options_v1(uuid) is 'The services an appointment can be booked for on behalf of a client, each with the practitioners who give it';

-- ── the rules on a session and on who leads it ────────────────────────
-- What a session is held to, whoever writes it.
-- restates 1263
create or replace function public.sessions_rules()
returns trigger language plpgsql set search_path = public as $fn$
declare
  v_service public.services;
  v_placed boolean;
  v_chosen boolean := tg_op = 'INSERT';
  v_refusal text;
begin
  new.occupied := tstzrange(new.starts_at - make_interval(mins => new.buffer_before_minutes),
                            new.ends_at + make_interval(mins => new.buffer_after_minutes), '[)');
  select * into v_service from public.services s where s.id = new.service_id and s.workspace_id = new.workspace_id;
  if v_service.offered_as is null then
    raise exception 'a session is of a service offered as one' using errcode = 'DKO01', detail = 'service_not_offered';
  end if;
  if v_service.offered_as = 'appointment' and new.capacity <> 1 then
    raise exception 'an appointment holds one person' using errcode = 'DKO01', detail = 'appointment_capacity';
  end if;
  if new.room_id is null and v_service.offered_as = 'appointment' and coalesce(v_service.delivery, 'on_site') <> 'online' then
    raise exception 'an appointment on site has its room' using errcode = 'DKO01', detail = 'room_required';
  end if;
  if not exists (select 1 from public.session_practitioner_services ps
                  where ps.practitioner_id = new.practitioner_id and ps.service_id = new.service_id) then
    raise exception 'the practitioner gives this service' using errcode = 'DKO01', detail = 'practitioner_service';
  end if;
  -- asked when what was chosen is new, never when a session that stands is moved in time, called off or completed
  if not v_chosen then
    v_chosen := (new.service_id, new.practitioner_id, new.room_id) is distinct from (old.service_id, old.practitioner_id, old.room_id);
  end if;
  if v_chosen then
    v_refusal := public.session_place_refusal(new.workspace_id, new.service_id, new.practitioner_id, new.room_id,
      case when new.room_id is null then null
           when new.engagement_id is not null then array[new.engagement_id]
           -- several in force and none chosen yet: one that allows the room is enough
           else public.session_engagements_in_force(new.workspace_id, new.practitioner_id, new.service_id,
             (select (new.starts_at at time zone w.timezone)::date from public.workspaces w where w.id = new.workspace_id)) end);
    if v_refusal is not null then
      raise exception '%', case v_refusal
          when 'practitioner_activity' then 'the practitioner does not teach in this activity'
          when 'room_activity' then 'the room is not one of this activity'
          else 'the room is not one of the practitioner''s engagement' end using errcode = 'DKO02', detail = v_refusal;
    end if;
  end if;
  if public.session_state_occupies(new.state) then
    v_placed := tg_op = 'INSERT';
    if not v_placed then
      v_placed := (new.practitioner_id, new.occupied) is distinct from (old.practitioner_id, old.occupied)
                  or not public.session_state_occupies(old.state);
    end if;
    if v_placed then
      perform public.session_leaders_lock(array(select l.practitioner_id from public.session_leaders l where l.session_id = new.id)
                                          || new.practitioner_id);
    end if;
    if public.session_practitioner_taken(new.workspace_id, new.practitioner_id, new.occupied, new.id) then
      raise exception 'the practitioner is already taken then' using errcode = 'DKO02', detail = 'practitioner_taken';
    end if;
    -- Only the sessions are asked here, not session_room_taken: that one also counts the bookings of the room's place, and
    -- those are refused by session_shared_room_guard, after its lock and in its own words (DKO15). Asked here, they would
    -- be refused first as another class, and a timetable that skips a booked day would stop instead.
    if new.room_id is not null and exists (
         select 1 from public.sessions o
          where o.workspace_id = new.workspace_id and o.id <> new.id and o.room_id = new.room_id
            and public.session_state_occupies(o.state) and o.occupied && new.occupied) then
      raise exception 'the room is already taken then' using errcode = 'DKO02', detail = 'room_taken';
    end if;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.sessions_rules() from public, anon, authenticated;
comment on function public.sessions_rules() is 'The rules on a session, whoever writes it: its service, its room and its practitioner, and that both are free';

-- Chooses the engagement a session that stands is given under, for its lead or for the teacher [p_practitioner_id].
-- restates 1260, as 1331 left it
create or replace function public.session_engagement_set_v1(p_workspace_id uuid, p_session_id uuid, p_engagement_id uuid,
  p_expected_revision integer default null, p_practitioner_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_s public.sessions;
begin
  perform public.command_actor(p_workspace_id, 'manageServices', 'sessions',
    'only whoever manages the services chooses a session''s engagement');
  if p_engagement_id is null then
    raise exception 'a session is given under an engagement' using errcode = 'DKO01', detail = 'engagement_not_in_force';
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id for update;
  if v_s.id is null then
    raise exception 'not a session of this business' using errcode = 'DKO01', detail = 'session_unknown';
  end if;
  if p_expected_revision is not null and v_s.revision <> p_expected_revision then
    raise exception 'the session changed since it was read' using errcode = 'DKO05', detail = 'session_changed';
  end if;
  if coalesce(p_practitioner_id, v_s.practitioner_id) = v_s.practitioner_id then
    update public.sessions set engagement_id = p_engagement_id, revision = revision + 1
     where id = v_s.id returning * into v_s;
  else
    update public.session_leaders set engagement_id = p_engagement_id
     where session_id = v_s.id and practitioner_id = p_practitioner_id and role = 'teacher';
    if not found then
      perform public.refuse('DKO01', '{"reason": "leader_unknown"}'::jsonb, 'this person does not teach this session');
    end if;
    update public.sessions set revision = revision + 1 where id = v_s.id returning * into v_s;
  end if;
  -- chosen by a person, it is for the room the session stands in; the rooms of the activity are not asked again
  if v_s.room_id is not null and not public.session_engagement_takes_room(p_engagement_id, v_s.room_id) then
    raise exception 'the room is not one of the practitioner''s engagement' using errcode = 'DKO02', detail = 'room_engagement';
  end if;
  return jsonb_build_object('session_id', v_s.id, 'engagement_id', p_engagement_id, 'revision', v_s.revision,
                            'practitioner_id', coalesce(p_practitioner_id, v_s.practitioner_id));
end;
$fn$;
revoke execute on function public.session_engagement_set_v1(uuid, uuid, uuid, integer, uuid) from public, anon;
comment on function public.session_engagement_set_v1(uuid, uuid, uuid, integer, uuid) is 'Chooses the engagement a session is given under, for its lead or for one of its teachers; one with rooms names the room of the session';

-- The leaders of a class as a request gives them, checked and in their order.
-- restates 1331
create or replace function public.session_leaders_given(p_workspace_id uuid, p_service_id uuid, p_leaders jsonb, p_lead text default NULL)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_max int := (public.setting_value(p_workspace_id, 'sessions.max_leaders') #>> '{}')::int;
  v_leaders jsonb;
  v_who text;
begin
  if jsonb_typeof(p_leaders) is distinct from 'array'
     or exists (select 1 from jsonb_array_elements(p_leaders) x
                 where jsonb_typeof(x) <> 'object' or coalesce(x ->> 'role', '') not in ('teacher', 'organiser')
                    or coalesce(x ->> 'practitioner_id', '') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$') then
    perform public.refuse('DKO01', '{"reason": "leaders_malformed"}'::jsonb, 'a leader is a practitioner and what they do');
  end if;
  select jsonb_agg(jsonb_build_object('practitioner_id', (x ->> 'practitioner_id')::uuid, 'role', x ->> 'role') order by o)
    into v_leaders from jsonb_array_elements(p_leaders) with ordinality y(x, o);
  if v_leaders -> 0 ->> 'role' is distinct from 'teacher' then
    perform public.refuse('DKO01', '{"reason": "lead_not_teacher"}'::jsonb, 'the first of the leaders is a teacher');
  end if;
  if p_lead is not null and v_leaders -> 0 ->> 'practitioner_id' <> lower(p_lead) then
    perform public.refuse('DKO01', '{"reason": "lead_differs"}'::jsonb, 'the lead is the practitioner named');
  end if;
  select x ->> 'practitioner_id' into v_who from jsonb_array_elements(v_leaders) x group by 1 having count(*) > 1 limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_twice', 'practitioner_id', v_who), 'nobody leads a class twice');
  end if;
  if jsonb_array_length(v_leaders) > v_max then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'too_many_leaders', 'max', v_max), 'fewer people lead a class here');
  end if;
  select x ->> 'practitioner_id' into v_who from jsonb_array_elements(v_leaders) with ordinality y(x, o)
   where not exists (select 1 from public.session_practitioners p where p.workspace_id = p_workspace_id
                        and p.id = (x ->> 'practitioner_id')::uuid and p.retired_at is null)
   order by o limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_not_active', 'practitioner_id', v_who),
      'a leader is a practitioner of this business');
  end if;
  select x ->> 'practitioner_id' into v_who from jsonb_array_elements(v_leaders) with ordinality y(x, o)
   where x ->> 'role' = 'teacher'
     and not exists (select 1 from public.session_practitioner_services ps
                      where ps.practitioner_id = (x ->> 'practitioner_id')::uuid and ps.service_id = p_service_id)
   order by o limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_service', 'practitioner_id', v_who),
      'a teacher gives the service');
  end if;
  select x ->> 'practitioner_id' into v_who from jsonb_array_elements(v_leaders) with ordinality y(x, o)
   where x ->> 'role' = 'teacher'
     and public.session_place_refusal(p_workspace_id, p_service_id, (x ->> 'practitioner_id')::uuid) is not null
   order by o limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_activity', 'practitioner_id', v_who),
      'a teacher teaches in the activity of the class');
  end if;
  return v_leaders;
end;
$fn$;
revoke execute on function public.session_leaders_given(uuid, uuid, jsonb, text) from public, anon, authenticated;
comment on function public.session_leaders_given(uuid, uuid, jsonb, text) is 'The leaders of a class as a request gives them, checked and in their order';

-- What the leaders of a session are held to once a statement or the transaction ends.
-- restates 1331
create or replace function public.session_leaders_stand()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_id uuid;
  v_s public.sessions;
  v_lead public.session_leaders;
  v_count int;
  v_last int;
  v_who uuid;
  -- whose place in the activity is asked: everybody who teaches when the class is given another service, else the one written
  v_all boolean := false;
  v_leader uuid;
begin
  if tg_table_name = 'sessions' then
    v_id := new.id;
    v_all := new.service_id is distinct from old.service_id;
  elsif tg_op = 'DELETE' then
    v_id := old.session_id;
  else
    v_id := new.session_id;
    if tg_op = 'INSERT' then
      v_leader := new.id;
    elsif (new.practitioner_id, new.role) is distinct from (old.practitioner_id, old.role) then
      v_leader := new.id;
    end if;
  end if;
  select * into v_s from public.sessions s where s.id = v_id;
  if v_s.id is null then
    return null;
  end if;
  select count(*), max(l.position) into v_count, v_last from public.session_leaders l where l.session_id = v_id;
  select * into v_lead from public.session_leaders l where l.session_id = v_id and l.position = 0;
  if v_lead.id is null or v_count <> v_last + 1 then
    perform public.refuse('DKO01', '{"reason": "leaders_order"}'::jsonb, 'a class has a lead, and its leaders follow without a hole');
  end if;
  if v_lead.practitioner_id <> v_s.practitioner_id or v_lead.engagement_id is distinct from v_s.engagement_id then
    perform public.refuse('DKO01', '{"reason": "lead_differs"}'::jsonb, 'the lead is the practitioner the session names');
  end if;
  if v_count = 1 or v_s.state in ('completed', 'cancelled', 'expired') then
    return null;
  end if;
  if exists (select 1 from public.services v where v.workspace_id = v_s.workspace_id and v.id = v_s.service_id
                                               and v.offered_as = 'appointment') then
    perform public.refuse('DKO01', '{"reason": "appointment_one_leader"}'::jsonb, 'an appointment is given by one person');
  end if;
  select l.practitioner_id into v_who from public.session_leaders l
   where l.session_id = v_id and l.position > 0 and l.role = 'teacher'
     and not exists (select 1 from public.session_practitioner_services ps
                      where ps.practitioner_id = l.practitioner_id and ps.service_id = v_s.service_id)
   order by l.position limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_service', 'practitioner_id', v_who),
      'a teacher gives the service');
  end if;
  -- a class that stands keeps who teaches it when the activity is narrowed later
  if v_all or v_leader is not null then
    select l.practitioner_id into v_who from public.session_leaders l
     where l.session_id = v_id and l.position > 0 and l.role = 'teacher' and (v_all or l.id = v_leader)
       and public.session_place_refusal(v_s.workspace_id, v_s.service_id, l.practitioner_id) is not null
     order by l.position limit 1;
    if v_who is not null then
      perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_activity', 'practitioner_id', v_who),
        'a teacher teaches in the activity of the class');
    end if;
  end if;
  if public.session_state_occupies(v_s.state) then
    perform public.session_leaders_lock(array(select l.practitioner_id from public.session_leaders l where l.session_id = v_id));
    -- a statement of its own after the lock: it sees what the one waited for left
    select l.practitioner_id into v_who from public.session_leaders l
     where l.session_id = v_id and l.position > 0
       and public.session_practitioner_taken(v_s.workspace_id, l.practitioner_id, v_s.occupied, v_id)
     order by l.position limit 1;
    if v_who is not null then
      perform public.refuse('DKO02', jsonb_build_object('reason', 'leader_taken', 'practitioner_id', v_who),
        'someone who leads the class is already taken then');
    end if;
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_leaders_stand() from public, anon, authenticated;
comment on function public.session_leaders_stand() is 'The rules on who leads a session, asked when a statement or the transaction ends';

-- The timetable says why a date is refused: taken as before, or outside the activity or the engagement in the rule's words.
-- restates 1322: 3 of 237 lines change
create or replace function public.session_generate(p_entry_id uuid, p_until date, p_booked text default 'keep')
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  e public.session_timetable_entries;
  v_zone text;
  v_today date;
  v_day date;
  v_count int := 0;
  v_cap int;
  v_seen date[] := array[]::date[];
  x public.session_timetable_exceptions;
  v_on date;
  v_at time;
  v_practitioner uuid;
  v_room uuid;
  v_closed boolean;
  w record;
  s public.sessions;
  v_booked boolean;
  v_series uuid;
  v_made int := 0;
  v_changed int := 0;
  v_cancelled int := 0;
  v_affected uuid[] := array[]::uuid[];
  v_moved uuid[] := array[]::uuid[];
  v_called_off uuid[] := array[]::uuid[];
  v_detail text;
  v_start date;
  v_skipped jsonb := '[]'::jsonb;
  v_entry_leaders jsonb;
  v_leaders jsonb;
  v_capacity int;
begin
  perform public.session_timetable_lock((select t.workspace_id from public.session_timetable_entries t where t.id = p_entry_id));
  perform pg_advisory_xact_lock(hashtextextended('session_entry:' || p_entry_id::text, 0));
  select * into e from public.session_timetable_entries t where t.id = p_entry_id;
  if e.id is null then
    raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
  end if;
  -- the service first, then the sessions, as a change of its price takes them: a change under way is waited for and then
  -- read, and one that comes while the sessions are made waits and then finds them
  perform 1 from public.services v where v.workspace_id = e.workspace_id and v.id = e.service_id for share;
  -- everybody it may place, before the first session takes a room
  perform public.session_entries_lock(array[e.id]);
  v_entry_leaders := public.session_entry_leaders_list(e.id);
  select w0.timezone into v_zone from public.workspaces w0 where w0.id = e.workspace_id;
  v_today := (now() at time zone v_zone)::date;
  if e.course_series_id is not null then
    select cs.occurrences into v_cap from public.session_course_series cs where cs.id = e.course_series_id;
  end if;

  -- the sessions of a course are locked first and by their start, as booking the course locks them: neither waits for the other
  -- while it holds what the other needs
  perform 1 from public.sessions t
   where t.workspace_id = e.workspace_id and t.state = 'scheduled' and t.starts_at > now()
     and ((t.entry_id = e.id and t.course_series_id is not null) or t.course_series_id = e.course_series_id)
   order by t.starts_at, t.id for update;
  -- a course ends after its sessions and the closed days it steps over; the loop below stops at its last session
  p_until := greatest(p_until,
    (select max(t.recurrence_date) from public.sessions t where t.entry_id = e.id and t.state = 'scheduled'),
    case when v_cap is not null then e.valid_from + 7 * (v_cap + (select count(*)::int from public.closure_days c
      where c.workspace_id = e.workspace_id and c.day >= e.valid_from)) end);
  if e.retired_at is null then
    -- the first recurrence date to look at: today for a weekly entry (the past is left as it is), the first day for a course,
    -- whose sessions are counted from it (at most as many as its series holds, so the walk stays short)
    v_start := case when v_cap is null then greatest(e.valid_from, v_today) else e.valid_from end;
    v_day := v_start + ((e.weekday - extract(isodow from v_start)::int + 7) % 7);
    while v_day <= least(coalesce(e.valid_until, p_until), p_until) loop
      v_closed := exists (select 1 from public.closure_days c where c.workspace_id = e.workspace_id and c.day = v_day);
      if not v_closed then
        v_count := v_count + 1;
      end if;
      exit when v_cap is not null and v_count > v_cap;
      if v_day >= v_today then
        v_seen := v_seen || v_day;
        select * into x from public.session_timetable_exceptions t
         where t.entry_id = e.id and t.recurrence_date = v_day;
        select * into s from public.sessions t where t.entry_id = e.id and t.recurrence_date = v_day and t.occurrence_index = 0;
        v_booked := s.id is not null and exists (
          select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled');
        v_on := coalesce(x.moved_to_date, v_day);
        v_at := coalesce(x.moved_to_time, e.starts_local);
        if v_on <> v_day then
          v_closed := exists (select 1 from public.closure_days c where c.workspace_id = e.workspace_id and c.day = v_on);
        end if;

        if v_closed or x.kind = 'cancelled' then
          if s.id is not null and s.state = 'scheduled' then
            if v_booked and p_booked = 'keep' then
              v_affected := v_affected || s.id;
            elsif v_booked and p_booked = 'move' then
              raise exception 'a class taken off the timetable cannot move with the people who booked it'
                    using errcode = 'DKO06', detail = 'booked_move_removed', hint = v_day::text;
            else
              -- #3636 cancel: the people booked are let go, paid back and told; the session goes as it would unbooked
              if v_booked then
                perform public.session_booked_call_off(s);
                v_called_off := v_called_off || s.id;
              end if;
              update public.sessions set state = 'cancelled',
                     state_reason = case when v_closed then 'closed' else 'exception' end
               where id = s.id;
              v_cancelled := v_cancelled + 1;
            end if;
          end if;
        else
          v_practitioner := coalesce(x.practitioner_id, e.practitioner_id);
          v_leaders := public.session_leaders_led_by(coalesce(x.leaders, v_entry_leaders), v_practitioner);
          v_capacity := coalesce(x.capacity, e.capacity);
          v_room := coalesce(x.room_id, e.room_id);
          select * into w from public.session_wall_instant(v_on, v_at, v_zone, e.dst_policy);
          -- the course follows the entry as the service does; a session that has begun stays in what it was given as
          v_series := case when greatest(s.starts_at, w.instant) > now() then e.course_series_id else s.course_series_id end;
          begin
            if s.id is null then
              insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, course_series_id, starts_at,
                                           ends_at, buffer_before_minutes, buffer_after_minutes, occupied, capacity, origin,
                                           state, entry_id, recurrence_date, occurrence_index, entry_revision, wall_note)
              values (e.workspace_id, e.service_id, v_practitioner, v_room, e.course_series_id, w.instant,
                      w.instant + make_interval(mins => e.duration_minutes), e.buffer_before_minutes, e.buffer_after_minutes,
                      tstzrange(w.instant, w.instant, '[)'), v_capacity, 'timetable', 'scheduled', e.id, v_day, 0, e.revision,
                      w.note)
              on conflict (entry_id, recurrence_date, occurrence_index) where entry_id is not null do nothing
              returning * into s;
              if s.id is not null and jsonb_array_length(v_leaders) > 1 then
                perform public.session_leaders_write(s.id, v_leaders);
              end if;
              v_made := v_made + 1;
            elsif s.state = 'scheduled' or (s.state = 'cancelled' and s.state_reason in ('closed', 'exception', 'entry_changed'))
            then
              if s.starts_at is distinct from w.instant
                 or s.ends_at is distinct from w.instant + make_interval(mins => e.duration_minutes)
                 or s.practitioner_id is distinct from v_practitioner or s.room_id is distinct from v_room
                 or s.service_id is distinct from e.service_id or s.capacity is distinct from v_capacity
                 or s.course_series_id is distinct from v_series
                 or s.buffer_before_minutes is distinct from e.buffer_before_minutes
                 or s.buffer_after_minutes is distinct from e.buffer_after_minutes or s.state <> 'scheduled' then
                -- a booking under way is waited for, then seen: whether somebody is booked decides what happens here
                perform 1 from public.sessions t where t.id = s.id for update;
                v_booked := exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled');
                if v_booked and p_booked = 'keep' then
                  v_affected := v_affected || s.id;
                else
                  -- #3636 cancel: the people booked are let go first; the session then follows the change without them
                  if v_booked and p_booked = 'cancel' then
                    perform public.session_booked_call_off(s);
                    v_called_off := v_called_off || s.id;
                  end if;
                  -- the session and its leaders move together: who leads it is judged when both are written
                  set constraints public.session_leaders_stand, public.session_leaders_stand_on_session deferred;
                  update public.sessions
                     set service_id = e.service_id, practitioner_id = v_practitioner, room_id = v_room,
                         starts_at = w.instant, ends_at = w.instant + make_interval(mins => e.duration_minutes),
                         buffer_before_minutes = e.buffer_before_minutes, buffer_after_minutes = e.buffer_after_minutes,
                         capacity = v_capacity, course_series_id = v_series,
                         left_course_booked = v_series is null and (left_course_booked or (course_series_id is not null and v_booked)),
                         state = 'scheduled', state_reason = null,
                         entry_revision = e.revision, wall_note = w.note, revision = revision + 1
                   where id = s.id
                  returning * into s;
                  perform public.session_leaders_write(s.id, v_leaders);
                  set constraints public.session_leaders_stand, public.session_leaders_stand_on_session immediate;
                  -- #3636 move: the people booked keep their place and are told of the session as it now stands
                  if v_booked and p_booked = 'move' then
                    perform public.session_booked_moved(s);
                    v_moved := v_moved || s.id;
                  end if;
                  v_changed := v_changed + 1;
                end if;
              elsif public.session_leaders_list(s.id) is distinct from v_leaders then
                perform public.session_leaders_write(s.id, v_leaders);
                update public.sessions set revision = revision + 1, entry_revision = e.revision where id = s.id;
                v_changed := v_changed + 1;
              end if;
            end if;
          exception when sqlstate 'DKO15' then
            -- #4690 a booking holds the room's place then: the occurrence is skipped and reported, never double-booked
            get stacked diagnostics v_detail = pg_exception_detail;
            v_skipped := v_skipped || jsonb_build_object('date', v_on, 'reason',
              case when v_detail = 'room_reserved' then 'room_reserved' else 'room_place_booked' end);
          when sqlstate 'DKO02' then
            get stacked diagnostics v_detail = pg_exception_detail;
            raise exception '% on %', case when v_detail = 'room_taken' then 'the room is already taken'
                    when v_detail in ('room_activity', 'practitioner_activity', 'room_engagement') then sqlerrm
                    else 'the practitioner is already taken' end,
                  v_on using errcode = 'DKO02', detail = v_detail, hint = v_on::text;
          end;
        end if;
      end if;
      v_day := v_day + 7;
    end loop;
  end if;

  -- the entry's later sessions it no longer makes (retired, shortened, moved to another weekday, a course already whole)
  for s in
    select * from public.sessions t
     where t.entry_id = e.id and t.recurrence_date >= v_today and t.recurrence_date <= p_until
       and t.state = 'scheduled' and not (t.recurrence_date = any (v_seen))
  loop
    if exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled') then
      if p_booked = 'keep' then
        v_affected := v_affected || s.id;
        continue;
      elsif p_booked = 'move' then
        raise exception 'a class taken off the timetable cannot move with the people who booked it'
              using errcode = 'DKO06', detail = 'booked_move_removed', hint = s.recurrence_date::text;
      end if;
      perform public.session_booked_call_off(s);
      v_called_off := v_called_off || s.id;
    end if;
    update public.sessions set state = 'cancelled', state_reason = 'entry_changed' where id = s.id;
    v_cancelled := v_cancelled + 1;
  end loop;

  -- a course is booked whole: a session in it that nobody booked loses the price it had as a class. Each is locked first, as
  -- a booking locks it, and asked for its bookings again: a booking under way keeps the price it was made at
  if e.course_series_id is not null then
    for s in
      select * from public.sessions t
       where t.entry_id = e.id and t.course_series_id is not null and t.state = 'scheduled' and t.starts_at > now()
         and t.offered_price_minor is not null
       order by t.id for update
    loop
      update public.sessions t set offered_price_minor = null, currency = null
       where t.id = s.id
         and not exists (select 1 from public.session_bookings b where b.session_id = t.id and b.state <> 'cancelled');
    end loop;
  end if;

  -- the sessions made, changed or freed above cost what the service costs now; a price alone is not told as a change
  perform public.session_prices_follow(e.workspace_id, e.service_id, e.id);

  return jsonb_build_object('made', v_made, 'changed', v_changed, 'cancelled', v_cancelled,
                            'affected', to_jsonb(v_affected), 'skipped', v_skipped,
                            'moved', to_jsonb(v_moved), 'called_off', to_jsonb(v_called_off));
end;
$fn$;
revoke execute on function public.session_generate(uuid, date, text) from public, anon, authenticated;
comment on function public.session_generate(uuid, date, text) is 'Writes the sessions of a timetable entry up to a day, as the entry and its exceptions stand';

-- ── the engagement's rooms and hours saved and read ────────────────────
-- Creates or edits a practitioner with their services, their week and, where sent, their engagements.
-- restates 1348: 44 of 141 lines change
create or replace function public.session_practitioner_save_v1(p_workspace_id uuid, p_id uuid, p_display_name text, p_public_lines text, p_service_ids uuid[], p_hours jsonb, p_expected_revision integer default NULL, p_engagements jsonb default NULL, p_travel_minutes integer default NULL)
returns uuid language plpgsql set search_path = public as $fn$
declare
  v_id uuid;
  v_item jsonb;
  v_engagement uuid;
  v_rooms uuid[];
  -- every engagement the list names, each with its id: those added get theirs here
  v_named jsonb := '[]'::jsonb;
begin
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not save a practitioner' using errcode = 'DKN01';
  end if;
  if not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'only whoever manages the services saves a practitioner' using errcode = 'DKN01';
  end if;
  if p_hours is not null and jsonb_typeof(p_hours) <> 'array' then
    raise exception 'the hours are a list' using errcode = 'DKO01', detail = 'hours_shape';
  end if;
  if p_engagements is not null and jsonb_typeof(p_engagements) <> 'array' then
    raise exception 'the engagements are a list' using errcode = 'DKO01', detail = 'engagements_shape';
  end if;
  if p_id is null then
    insert into public.session_practitioners (workspace_id, display_name, public_lines)
    values (p_workspace_id, btrim(p_display_name), btrim(coalesce(p_public_lines, '')))
    returning id into v_id;
  else
    update public.session_practitioners
       set display_name = btrim(p_display_name), public_lines = btrim(coalesce(p_public_lines, ''))
     where id = p_id and workspace_id = p_workspace_id
       and (p_expected_revision is null or revision = p_expected_revision)
    returning id into v_id;
    -- #4801: written over the revision read only; another manager's change since is never overwritten
    if v_id is null and p_expected_revision is not null
       and exists (select 1 from public.session_practitioners where id = p_id and workspace_id = p_workspace_id) then
      raise exception 'the practitioner changed since it was read' using errcode = 'DKO05', detail = 'practitioner_changed';
    end if;
    if v_id is null then
      raise exception 'not a practitioner of this business' using errcode = 'DKO01', detail = 'practitioner_unknown';
    end if;
  end if;
  -- an app that does not know the minutes sends none and leaves them; no minutes is no row. The practitioner's own row is
  -- written above in every case, so its revision moves on for a change of the minutes alone too
  if p_travel_minutes = 0 then
    delete from public.session_practitioner_travel where workspace_id = p_workspace_id and practitioner_id = v_id;
  elsif p_travel_minutes is not null then
    insert into public.session_practitioner_travel (practitioner_id, workspace_id, minutes)
    values (v_id, p_workspace_id, p_travel_minutes)
    on conflict (practitioner_id) do update set minutes = excluded.minutes;
  end if;
  -- the services and the week are written whole: what the sheet holds is what the practitioner keeps
  delete from public.session_practitioner_services where workspace_id = p_workspace_id and practitioner_id = v_id;
  insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
  select p_workspace_id, v_id, s from unnest(coalesce(p_service_ids, '{}'::uuid[])) as s;
  delete from public.session_practitioner_hours where workspace_id = p_workspace_id and practitioner_id = v_id;
  insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
  select p_workspace_id, v_id, (h ->> 'weekday')::int, (h ->> 'on_date')::date, (h ->> 'starts')::time,
         (h ->> 'ends')::time, coalesce((h ->> 'available')::boolean, true)
    from jsonb_array_elements(coalesce(p_hours, '[]'::jsonb)) as h;
  -- #4352: the engagements are not written whole: those named by id are ended (first, so one ended on a day and the next
  -- begun that day never meet), the others are added, and an engagement the list does not name is kept as it is
  for v_item in select e from jsonb_array_elements(coalesce(p_engagements, '[]'::jsonb)) as e where e ? 'id' loop
    update public.session_practitioner_engagements
       -- an engagement named for its rooms or its hours alone keeps its end
       set valid_until = case when v_item ? 'valid_until' or not v_item ?| array['room_ids', 'hours']
                              then (v_item ->> 'valid_until')::date else valid_until end
     where id = (v_item ->> 'id')::uuid and practitioner_id = v_id and workspace_id = p_workspace_id;
    if not found then
      raise exception 'not an engagement of this practitioner' using errcode = 'DKO01', detail = 'engagement_unknown';
    end if;
    v_named := v_named || jsonb_build_array(v_item);
  end loop;
  for v_item in select e from jsonb_array_elements(coalesce(p_engagements, '[]'::jsonb)) as e where not e ? 'id' loop
    insert into public.session_practitioner_engagements (workspace_id, practitioner_id, kind, valid_from, valid_until)
    values (p_workspace_id, v_id, v_item ->> 'kind', (v_item ->> 'valid_from')::date, (v_item ->> 'valid_until')::date)
    returning id into v_engagement;
    v_named := v_named || jsonb_build_array(v_item || jsonb_build_object('id', v_engagement));
    if v_item ->> 'member_id' is not null then
      insert into public.session_practitioner_engagement_members (engagement_id, workspace_id, member_id)
      values (v_engagement, p_workspace_id, (v_item ->> 'member_id')::uuid);
    end if;
    if v_item ->> 'supplier_id' is not null then
      insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id)
      values (v_engagement, p_workspace_id, (v_item ->> 'supplier_id')::uuid);
    end if;
    -- said now, not when the transaction ends: an employee names a member, a contractor or a supplied practitioner a supplier
    if (v_item ->> 'kind' = 'employee' and v_item ->> 'member_id' is null)
       or (v_item ->> 'kind' in ('contractor', 'supplied') and v_item ->> 'supplier_id' is null) then
      raise exception 'an employee is linked to a member, a contractor or a supplied practitioner to a supplier'
        using errcode = 'DKO01', detail = 'engagement_link';
    end if;
    -- the services it covers, among those the practitioner gives (written above); none named covers them all
    if jsonb_typeof(v_item -> 'service_ids') = 'array' then
      if exists (select 1 from jsonb_array_elements_text(v_item -> 'service_ids') as s
                  where not exists (select 1 from public.session_practitioner_services ps
                                     where ps.practitioner_id = v_id and ps.service_id = s::uuid)) then
        raise exception 'the practitioner gives this service' using errcode = 'DKO01', detail = 'practitioner_service';
      end if;
      insert into public.session_practitioner_engagement_services (engagement_id, workspace_id, service_id)
      select distinct v_engagement, p_workspace_id, s::uuid from jsonb_array_elements_text(v_item -> 'service_ids') as s;
    end if;
  end loop;
  -- an engagement's rooms and hours are written whole where they are sent and left where they are not
  for v_item in select e from jsonb_array_elements(v_named) as e where e ?| array['room_ids', 'hours'] loop
    v_engagement := (v_item ->> 'id')::uuid;
    if v_item ? 'room_ids' then
      begin
        v_rooms := array(select distinct x::uuid
                           from jsonb_array_elements_text(coalesce(nullif(v_item -> 'room_ids', 'null'::jsonb), '[]'::jsonb)) x);
      exception when invalid_text_representation or invalid_parameter_value then
        raise exception 'the rooms of an engagement are a list of rooms' using errcode = 'DKO01', detail = 'engagement_rooms';
      end;
      -- a room no longer in use stays where it stands already and is not added
      if exists (select 1 from unnest(v_rooms) as i
                  where not exists (select 1 from public.session_rooms r
                                     where r.workspace_id = p_workspace_id and r.id = i
                                       and (r.retired_at is null
                                            or exists (select 1 from public.session_practitioner_engagement_rooms x
                                                        where x.engagement_id = v_engagement and x.room_id = i)))) then
        raise exception 'a room of an engagement is one of this business' using errcode = 'DKO01', detail = 'engagement_rooms';
      end if;
      delete from public.session_practitioner_engagement_rooms x where x.engagement_id = v_engagement;
      insert into public.session_practitioner_engagement_rooms (engagement_id, workspace_id, room_id)
      select v_engagement, p_workspace_id, i from unnest(v_rooms) as i;
    end if;
    if v_item ? 'hours' then
      delete from public.session_practitioner_engagement_hours x where x.engagement_id = v_engagement;
      begin
        insert into public.session_practitioner_engagement_hours (engagement_id, workspace_id, weekday, starts, ends)
        select distinct v_engagement, p_workspace_id, (h ->> 'weekday')::int, (h ->> 'starts')::time, (h ->> 'ends')::time
          from jsonb_array_elements(coalesce(nullif(v_item -> 'hours', 'null'::jsonb), '[]'::jsonb)) as h;
      exception when check_violation or not_null_violation or invalid_text_representation or invalid_parameter_value
                  or invalid_datetime_format or datetime_field_overflow or numeric_value_out_of_range then
        raise exception 'the hours of an engagement are a weekday with a start before its end'
          using errcode = 'DKO01', detail = 'engagement_hours';
      end;
    end if;
  end loop;
  return v_id;
end;
$fn$;
revoke execute on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, integer, jsonb, integer) from public, anon;
comment on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, integer, jsonb, integer) is 'Creates or edits a practitioner with their services, their week and, where sent, their engagements with the services, rooms and hours of each';

-- The engagements of a practitioner, or of all, as whoever asks may read them.
-- restates 1260
create or replace function public.session_practitioner_engagements_v1(p_workspace_id uuid, p_practitioner_id uuid default NULL)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_word_only boolean := public.mcp_is_delegated();
  v_suppliers boolean;
  v_pay boolean;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'only whoever reads the practitioners reads their engagements' using errcode = 'DKN01';
  end if;
  v_suppliers := not v_word_only and public.has_permission(p_workspace_id, 'managePurchases');
  v_pay := not v_word_only and public.has_permission(p_workspace_id, 'viewPay');
  return coalesce((
    select jsonb_agg(
             jsonb_build_object('id', e.id, 'practitioner_id', e.practitioner_id, 'kind', e.kind,
                                'valid_from', e.valid_from, 'valid_until', e.valid_until,
                                'service_ids', coalesce((select jsonb_agg(x.service_id order by x.service_id)
                                                           from public.session_practitioner_engagement_services x
                                                          where x.engagement_id = e.id), '[]'::jsonb),
                                'room_ids', coalesce((select jsonb_agg(x.room_id order by x.room_id)
                                                        from public.session_practitioner_engagement_rooms x
                                                       where x.engagement_id = e.id), '[]'::jsonb),
                                'hours', coalesce((select jsonb_agg(jsonb_build_object('weekday', x.weekday, 'starts', x.starts, 'ends', x.ends)
                                                                    order by x.weekday, x.starts, x.ends)
                                                     from public.session_practitioner_engagement_hours x
                                                    where x.engagement_id = e.id), '[]'::jsonb))
             || case when v_suppliers and l_s.supplier_id is not null then jsonb_build_object(
                  'supplier_id', l_s.supplier_id,
                  'supplier_name', (select s.name from public.suppliers s where s.workspace_id = e.workspace_id and s.id = l_s.supplier_id))
                else '{}'::jsonb end
             || case when v_pay and l_m.member_id is not null then jsonb_build_object('member_id', l_m.member_id,
                  'employment', jsonb_build_object(
                  'employed', public.employment_on(l_m.member_id, public.workspace_today(p_workspace_id))))
                else '{}'::jsonb end
             order by e.practitioner_id, e.valid_from nulls first, e.kind)
      from public.session_practitioner_engagements e
      left join public.session_practitioner_engagement_members l_m on l_m.engagement_id = e.id
      left join public.session_practitioner_engagement_suppliers l_s on l_s.engagement_id = e.id
     where e.workspace_id = p_workspace_id and (p_practitioner_id is null or e.practitioner_id = p_practitioner_id)), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_practitioner_engagements_v1(uuid, uuid) from public, anon;
comment on function public.session_practitioner_engagements_v1(uuid, uuid) is 'The engagements of a practitioner, or of all, with the services, rooms and hours of each; the supplier and the member by their own rights';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('service_category_rooms', null),
('service_category_practitioners', null),
('session_practitioner_engagement_rooms', 'manageServices'),
('session_practitioner_engagement_hours', 'manageServices');
-- END EXPORT TABLE ROWS

select public.set_deskilo_schema_version(1394);
