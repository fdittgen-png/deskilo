-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one table with the existing texts as its rows; services.category_id; create_service_v1 patched at asserted anchors of its live
--  definition; export_workspace_records patched at an asserted anchor of 1013's definition)
--
-- #4529 (FIN-04, #4500 package 4) -- the categories a service is listed under are the business's own records.
--   * service_categories(workspace_id, code, label, sort_order, built_in, retired_at). Never deleted, only retired; its code and
--     business never move. Two active categories of a business do not share a label (case and edge spaces aside). A label is the
--     business's own words, at most 40 characters like the text it replaces. No category is built in yet: the column is the one
--     every master-data table carries, so a business's starter list can be added without a new shape.
--   * services.category_id names the record. The text column `category` stays beside it as the label the category has now, kept by
--     a trigger: a rename rewrites the text of the services that hold the category. So the public page, the exports and every reader
--     of the text read what they read, and nothing is orphaned.
--   * COMPATIBILITY, dropped with the next major version (as the old VAT name was): a writer that sends only the text of a category,
--     an app that has not been updated, is given the record of the category of that label, active or already held. A label that names
--     none is refused with DKX04: nothing makes a category from a word, so there is no free text. The app's sheet, create_service_v1
--     and every new writer send category_id; an assistant (mcp_delegated) writes no service at all.
--   * The existing texts become categories in this file: one per distinct text of a business (case and edge spaces folded, the
--     spelling of the oldest service kept), put in the order the services were grouped in, alphabetical; every service is given its record.
--   * A category is named by its identity. One that is not the business's, or that is retired and not already on the service, is
--     refused with DKX04 (service_category_unknown). A retired category stays on the services that hold it.
--   * service_category_save_v1 (a new category, a rename, an order) and service_category_retire_v1 (retire and bring back) are the
--     commands, for the right workspaceSettings and the feature serviceCategories (a child of services).
--   * The table joins the business's export.
-- A refusal carries DKX04 (checked free in lib/core/codes/dk_code.dart; its words are the app's).

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('serviceCategories', 'services', true, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- a default-on feature that is not core reads as off where the business's flags do not hold the key (feature_raw, 0227): the
-- existing businesses are given it
update public.workspaces set feature_flags = feature_flags || '{"serviceCategories": true}'::jsonb
 where not (coalesce(feature_flags, '{}'::jsonb) ? 'serviceCategories');

create table public.service_categories (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  code text not null check (code ~ '^[a-z][a-z0-9_]{0,39}$'),
  label text not null default '' check (char_length(label) <= 40),
  sort_order int not null default 1000 check (sort_order between 0 and 100000),
  built_in boolean not null default false,
  retired_at timestamptz,
  check (built_in or btrim(label) <> ''),
  unique (workspace_id, code)
);
select public.ensure_system_columns('service_categories');
create unique index service_categories_active_label on public.service_categories (workspace_id, lower(btrim(label)))
  where retired_at is null and btrim(label) <> '';
select public.ensure_table_guards('public.service_categories');

-- the rules of a row: never deleted (but with its business), its code, business and built-in kind never move
create or replace function public.service_categories_guard()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' then
    if pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      return old;
    end if;
    raise exception 'a service category is retired, never deleted' using errcode = 'DKX04', detail = 'category_fixed';
  end if;
  if new.workspace_id <> old.workspace_id or new.code <> old.code or new.built_in <> old.built_in then
    raise exception 'the code of a service category never changes' using errcode = 'DKX04', detail = 'category_fixed';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.service_categories_guard() from public, anon, authenticated;
create trigger service_categories_rules before update or delete on public.service_categories
  for each row execute function public.service_categories_guard();

-- the service names the record it is listed under
-- audience: all row readers
alter table public.services
  add column if not exists category_id uuid references public.service_categories (id);
-- a compiled form of the stamp function cached earlier in the session rebuilds a row without the new column
alter function public.system_columns_stamp() cost 100;
create index services_category_id on public.services (category_id) where category_id is not null;

-- ── the texts the services already carry become the business's categories ────────────────────────────────
-- one per distinct text of a business (case and edge spaces folded, the spelling of the oldest service kept), in alphabetical order, as the
-- services were grouped; the service is given the record, and its text is the label (the first spelling).
insert into public.service_categories (workspace_id, code, label, sort_order)
select t.workspace_id, 'c_' || left(md5(t.workspace_id::text || '|' || t.folded), 8), t.label,
       (row_number() over (partition by t.workspace_id order by t.folded)) * 10
  from (select s.workspace_id, lower(btrim(s.category)) as folded, (array_agg(left(btrim(s.category), 40) order by s.created_at, s.id))[1] as label
          from public.services s
         where nullif(btrim(s.category), '') is not null
         group by s.workspace_id, lower(btrim(s.category))) t;

update public.services s
   set category_id = c.id, category = c.label
  from public.service_categories c
 where c.workspace_id = s.workspace_id
   and c.code = 'c_' || left(md5(s.workspace_id::text || '|' || lower(btrim(s.category))), 8)
   and nullif(btrim(s.category), '') is not null;

-- ── the one rule, at every door: a service holds a category of its business ──────────────────────────────
-- By identity (the identity is new or changed): it must be one of the business's, and active. By text (the text is new or changed
-- while the identity is not; compatibility, see the header): the active category of that label, else the one the service already
-- holds, else DKX04: a category is never made from a word. Clearing
-- the identity clears the text, and clearing the text clears the identity.
create or replace function public.services_category_rules()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  c public.service_categories;
  v_text text;
  -- a service moved to another business must hold a category of that one
  v_moved boolean := tg_op = 'UPDATE' and new.workspace_id is distinct from old.workspace_id;
begin
  if tg_op = 'UPDATE' and not v_moved and new.category_id is not distinct from old.category_id and new.category is not distinct from old.category then
    return new;
  end if;
  if new.category_id is not null and (tg_op = 'INSERT' or v_moved or new.category_id is distinct from old.category_id) then
    select * into c from public.service_categories x where x.id = new.category_id and x.workspace_id = new.workspace_id;
    if c.id is null then
      raise exception 'service_category_unknown' using errcode = 'DKX04', detail = 'service_category_unknown';
    end if;
    if c.retired_at is not null then
      raise exception 'service_category_unknown' using errcode = 'DKX04', detail = 'service_category_unknown';
    end if;
    new.category := c.label;
  elsif new.category_id is null and tg_op = 'UPDATE' and old.category_id is not null and new.category is not distinct from old.category then
    new.category := null;
  else
    v_text := nullif(btrim(coalesce(new.category, '')), '');
    if new.category is null then
      new.category_id := null;
    elsif v_text is null or char_length(new.category) > 40 then
      -- a blank or too long text stays as it is: services_category_shape refuses it, as before
      return new;
    else
      select * into c from public.service_categories x
       where x.workspace_id = new.workspace_id and lower(btrim(x.label)) = lower(v_text)
       order by (x.retired_at is null) desc, x.sort_order limit 1;
      -- never made here: a label that names no category of the business, or a retired one the service does not hold, is refused
      if c.id is null or (c.retired_at is not null and c.id is distinct from case when tg_op = 'UPDATE' then old.category_id end) then
        raise exception 'service_category_unknown' using errcode = 'DKX04', detail = 'service_category_unknown';
      end if;
      new.category_id := c.id;
      new.category := c.label;
    end if;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.services_category_rules() from public, anon, authenticated;
create trigger services_category_rules before insert or update of category, category_id, workspace_id on public.services
  for each row execute function public.services_category_rules();

-- a rename of a category rewrites the text of the services that hold it
create or replace function public.service_categories_follow()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.label is distinct from old.label then
    update public.services set category = new.label where category_id = new.id;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.service_categories_follow() from public, anon, authenticated;
create trigger service_categories_follow after update of label on public.service_categories
  for each row execute function public.service_categories_follow();

-- ── writing: one command creates or edits, one retires or brings back ────────────────────────────────────
create or replace function public.service_category_save_v1(p_workspace_id uuid, p_request_id uuid, p_category jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_row public.service_categories;
  v_label text;
  v_order int;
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
  if v_row.id is null then
    insert into public.service_categories (workspace_id, code, label, sort_order)
    values (p_workspace_id, 'c_' || replace(left(gen_random_uuid()::text, 8), '-', ''), v_label, v_order)
    returning * into v_row;
  else
    update public.service_categories set label = v_label, sort_order = v_order where id = v_row.id returning * into v_row;
  end if;
  v_out := jsonb_build_object('id', v_row.id, 'code', v_row.code, 'label', v_row.label, 'sort_order', v_row.sort_order,
                              'built_in', v_row.built_in, 'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'service_category_save', v_digest, v_out);
end;
$fn$;
revoke execute on function public.service_category_save_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.service_category_save_v1(uuid, uuid, jsonb) to authenticated;

create or replace function public.service_category_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_row public.service_categories;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'serviceCategories', 'not allowed to maintain the service categories', 'the service categories are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'service_category_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.service_categories where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'service_category_unknown' using errcode = 'DKX04', detail = 'service_category_unknown';
  end if;
  -- bringing one back must not meet another active category of the same name
  if not coalesce(p_retired, true) and v_row.retired_at is not null and btrim(v_row.label) <> '' and exists (
       select 1 from public.service_categories c
        where c.workspace_id = p_workspace_id and c.retired_at is null and lower(btrim(c.label)) = lower(btrim(v_row.label))) then
    raise exception 'another active service category has this name' using errcode = 'DKX04', detail = 'label_taken';
  end if;
  update public.service_categories
     set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end
   where id = v_row.id returning * into v_row;
  v_out := jsonb_build_object('id', v_row.id, 'code', v_row.code, 'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'service_category_retire', v_digest, v_out);
end;
$fn$;
revoke execute on function public.service_category_retire_v1(uuid, uuid, uuid, boolean) from public, anon;
grant execute on function public.service_category_retire_v1(uuid, uuid, uuid, boolean) to authenticated;

-- ── the writers take the one rule ────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text language plpgsql as $fn$
begin
  if p_def is null or length(p_def) - length(replace(p_def, p_old, '')) <> length(p_old) then
    raise exception '1018: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end;
$fn$;

-- create_service_v1 (0888): a service is created with the identity of its category as well as with its text
do $create$
declare
  v_def text := pg_get_functiondef('public.create_service_v1(uuid, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_once(v_def, $a$'duration_minutes', 'category', 'is_public']$a$,
    $a$'duration_minutes', 'category', 'category_id', 'is_public']$a$, 'the allowed fields');
  v_def := pg_temp.anchor_once(v_def, $a$duration_minutes, category, is_public)$a$,
    $a$duration_minutes, category, category_id, is_public)$a$, 'the insert columns');
  v_def := pg_temp.anchor_once(v_def, $a$nullif(p_service ->> 'category', ''), coalesce((p_service ->> 'is_public')::boolean, false))$a$,
    $a$nullif(p_service ->> 'category', ''), nullif(p_service ->> 'category_id', '')::uuid, coalesce((p_service ->> 'is_public')::boolean, false))$a$, 'the insert values');
  v_def := pg_temp.anchor_once(v_def, $a$'category', 'is_public', 'sort_order'$a$,
    $a$'category', 'category_id', 'is_public', 'sort_order'$a$, 'the answer');
  execute v_def;
end
$create$;

-- export_workspace_records (1013): the table joins the business's export
do $export$
declare
  v_def text := pg_get_functiondef('public.export_workspace_records(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_once(v_def, $a$'supplier_contacts', 'payment_term_profiles',$a$,
    $a$'supplier_contacts', 'payment_term_profiles', 'service_categories',$a$, 'the exported tables');
  execute v_def;
end
$export$;

select public.set_deskilo_schema_version(1018);
