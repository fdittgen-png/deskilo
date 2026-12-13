-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (freelance_projects.category_id; project_work_v1 patched at asserted anchors of its live definition)
--
-- A project's category is one of the business's service categories (1018), not a word typed again.
--   * freelance_projects.category_id names the record. The text column `category` stays beside it: the label the category has
--     now (a rename of the category rewrites it), or, for a project whose text names no category, the text as it was typed.
--   * The existing texts are linked here: a project whose text is the label of an active category of its business (case and edge
--     spaces folded) is given that category; every other text is kept as it is, with no category, and the app shows it as not
--     a category. Nothing is made from a word.
--   * By identity: a category must be the business's own and active, else DKX04 (service_category_unknown).
--   * COMPATIBILITY: a writer that sends only the text (an app that has not been updated) is given the active category of that
--     label when there is one; any other text is kept, as before.
--   * project_work_v1's create files the category the app sends (`category_id`).

-- the project names the record it is grouped under
-- audience: all row readers
alter table public.freelance_projects
  add column if not exists category_id uuid references public.service_categories (id);
-- a compiled form of the stamp function cached earlier in the session rebuilds a row without the new column
alter function public.system_columns_stamp() cost 100;
create index if not exists freelance_projects_category_id on public.freelance_projects (category_id) where category_id is not null;

-- the one rule of a project's category: by identity, the business's own and active; by text, the active category of that label,
-- else the text alone
create or replace function public.freelance_projects_category_rules()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  c public.service_categories;
begin
  if new.category_id is not null then
    if tg_op = 'UPDATE' and new.category_id is not distinct from old.category_id and new.workspace_id = old.workspace_id then
      return new;
    end if;
    select * into c from public.service_categories x where x.id = new.category_id and x.workspace_id = new.workspace_id;
    if c.id is null or c.retired_at is not null then
      raise exception 'service_category_unknown' using errcode = 'DKX04', detail = 'service_category_unknown';
    end if;
    new.category := c.label;
    return new;
  end if;
  select * into c from public.service_categories x
   where x.workspace_id = new.workspace_id and x.retired_at is null and btrim(x.label) <> ''
     and lower(btrim(x.label)) = lower(btrim(coalesce(new.category, '')))
   order by x.sort_order limit 1;
  if c.id is not null then
    new.category_id := c.id;
    new.category := c.label;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.freelance_projects_category_rules() from public, anon, authenticated;
create trigger freelance_projects_category_rules before insert or update of category, category_id, workspace_id on public.freelance_projects
  for each row execute function public.freelance_projects_category_rules();

-- a rename of a category rewrites the text of the projects that hold it
create or replace function public.freelance_projects_follow_category()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.label is distinct from old.label then
    update public.freelance_projects set category = new.label where category_id = new.id;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.freelance_projects_follow_category() from public, anon, authenticated;
create trigger freelance_projects_follow_category after update of label on public.service_categories
  for each row execute function public.freelance_projects_follow_category();

-- the texts the projects already carry: a label of an active category of the business is linked, any other text is kept
update public.freelance_projects p
   set category_id = c.id, category = c.label
  from public.service_categories c
 where c.workspace_id = p.workspace_id and p.category_id is null and c.retired_at is null and btrim(c.label) <> ''
   and lower(btrim(c.label)) = lower(btrim(p.category));

-- create files the category the app sends
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) = 0 then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare
  v_def text;
  v_new text;
begin
  v_def := pg_get_functiondef('public.project_work_v1(uuid, text, jsonb)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$insert into public.freelance_projects values(key_id,w,(data->>'customer')::uuid,data->>'title',data->>'category',$o$,
    $n$insert into public.freelance_projects(id,workspace_id,customer,title,category,starts,ends,hours,budget,category_id) values(key_id,w,(data->>'customer')::uuid,data->>'title',data->>'category',$n$);
  if v_new is null then
    raise exception 'project_work_v1: anchor not found' using errcode = 'P0001';
  end if;
  v_new := pg_temp.anchor_replace(v_new,
    $o$(data->>'hours')::numeric,(data->>'budget')::numeric);$o$,
    $n$(data->>'hours')::numeric,(data->>'budget')::numeric,nullif(data->>'category_id','')::uuid);$n$);
  if v_new is null then
    raise exception 'project_work_v1: anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

select public.set_deskilo_schema_version(1164);
