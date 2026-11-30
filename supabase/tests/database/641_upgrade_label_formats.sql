-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4540 -- the upgrade of 1008 (#4523) over items and groups in the shape before it: an item's or a group's label format was a
-- text the owner typed (1 to 60 characters once trimmed, so never blank), no format list guarded it and nothing kept a lost one.
-- The texts hold the odd ones: an id as it is ('tag_58'), an id typed with capitals, spaces and signs (' Tag 58 ', 'SHELF-A4-2x7',
-- 'Tag 80' on a group), a text no format matches on two items and on a group ('Big red label', 'roll 62mm'), and an item with
-- none. The old shape is replayed by taking away what 1008 adds (the guard's triggers, the two label_template_lost columns), and
-- the block between the UPGRADE markers is 1008's own text (test/lint/master_upgrade_fixtures_test.dart holds it verbatim): it
-- adds them back, recompiles the system-columns stamp and runs the upgrade over the rows written before. The assertions read
-- that every text typed is either the format it named, now held by its id, or kept as typed in label_template_lost. Rolled back.
begin;
select plan(8);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004540' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.held(p_id int) returns text language sql stable as $f$
  select coalesce(label_template, '-') || '|' || coalesce(label_template_lost, '-') from public.services where id = pg_temp.u(p_id)
  union all
  select coalesce(label_template, '-') || '|' || coalesce(label_template_lost, '-') from public.item_groups where id = pg_temp.u(p_id)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'upgrade4540c@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(121), 'Upgrade 4540 labels', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "stockManagement": true}');

-- ── the shape before 1008: a typed text, no guard, nowhere to keep a lost one ──
drop trigger label_format_guard on public.services;
drop trigger label_format_guard on public.item_groups;
alter table public.services drop column label_template_lost;
alter table public.item_groups drop column label_template_lost;
insert into public.item_groups (id, workspace_id, name, label_template) values
  (pg_temp.u(521), pg_temp.u(121), 'Drinks', 'Tag 80'),
  (pg_temp.u(522), pg_temp.u(121), 'Rolls', 'roll 62mm');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, stockable, tracking, label_template)
select pg_temp.u(id), pg_temp.u(121), name, 100, true, 'piece', true, 'none', txt
  from (values (321, 'As it is', 'tag_58'),
               (322, 'Capitals and spaces', ' Tag 58 '),
               (323, 'Signs', 'SHELF-A4-2x7'),
               (324, 'No such format', 'Big red label'),
               (325, 'No such format again', 'Big red label'),
               (326, 'None', null)) v (id, name, txt);
create temp table typed as
  select id, label_template as txt from public.services where workspace_id = pg_temp.u(121)
  union all select id, label_template from public.item_groups where workspace_id = pg_temp.u(121);

-- BEGIN UPGRADE 1008_label_formats.sql
-- audience: all row readers (what an item's label format was before the upgrade, as readable as the format itself)
alter table public.services add column label_template_lost text check (char_length(label_template_lost) <= 60);
-- audience: all row readers (what a group's label format was before the upgrade, as readable as the format itself)
alter table public.item_groups add column label_template_lost text check (char_length(label_template_lost) <= 60);
-- The system columns' stamp rebuilds each row it stamps (jsonb_populate_record(new, ...)); a session that ran it before
-- these columns existed keeps its compiled form and would stamp them away. Touching its catalogue row (its cost stays
-- the default 100) recompiles it, so the upgrade below keeps what it writes in any session.
alter function public.system_columns_stamp() cost 100;

-- ── only a format the server knows; choosing one clears what was lost ──
create or replace function public.label_format_guard()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  if new.label_template is not null then
    if not exists (select 1 from public.label_formats f where f.key = new.label_template) then
      perform public.refuse('DKL02', jsonb_build_object('reason', 'label_format', 'format', left(new.label_template, 60)),
        'no such label format');
    end if;
    new.label_template_lost := null;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.label_format_guard() from public, anon, authenticated;
create trigger label_format_guard before insert or update of label_template on public.services
  for each row execute function public.label_format_guard();
create trigger label_format_guard before insert or update of label_template on public.item_groups
  for each row execute function public.label_format_guard();

-- ── the upgrade: a matching id is kept, any other text is cleared and named ──
do $upgrade$
declare
  r record;
  v_key text;
  v_lost int := 0;
begin
  for r in
    select 'item' as what, s.id, s.workspace_id, s.name, s.label_template from public.services s where s.label_template is not null
    union all
    select 'group', g.id, g.workspace_id, g.name, g.label_template from public.item_groups g where g.label_template is not null
  loop
    select f.key into v_key from public.label_formats f
     where f.key = lower(regexp_replace(btrim(r.label_template), '[^A-Za-z0-9]+', '_', 'g'));
    if v_key is not null then
      if r.what = 'item' then
        update public.services set label_template = v_key where id = r.id and label_template is distinct from v_key;
      else
        update public.item_groups set label_template = v_key where id = r.id and label_template is distinct from v_key;
      end if;
    else
      v_lost := v_lost + 1;
      raise notice '1008: label format to choose again: % % "%" (business %) held "%"', r.what, r.id, r.name, r.workspace_id, r.label_template;
      if r.what = 'item' then
        update public.services set label_template = null, label_template_lost = left(r.label_template, 60) where id = r.id;
      else
        update public.item_groups set label_template = null, label_template_lost = left(r.label_template, 60) where id = r.id;
      end if;
    end if;
  end loop;
  raise notice '1008: % label format(s) to choose again', v_lost;
end
$upgrade$;
-- END UPGRADE

-- ── nothing typed is lost ──
select is((select count(*) from typed t
             left join public.services s on s.id = t.id left join public.item_groups g on g.id = t.id
            where t.txt is not null
              and coalesce(s.label_template_lost, g.label_template_lost) is distinct from t.txt
              and coalesce(s.label_template, g.label_template) is distinct from lower(regexp_replace(btrim(t.txt), '[^A-Za-z0-9]+', '_', 'g')))::int, 0,
  'every text typed is the format it named or is kept as typed');
select is((select count(*) from public.services s where s.workspace_id = pg_temp.u(121) and s.label_template is not null
            and not exists (select 1 from public.label_formats f where f.key = s.label_template))::int
          + (select count(*) from public.item_groups g where g.workspace_id = pg_temp.u(121) and g.label_template is not null
            and not exists (select 1 from public.label_formats f where f.key = g.label_template))::int, 0,
  'and what an item or a group holds is a format the server knows');

-- ── the odd ones ──
select is(pg_temp.held(321), 'tag_58|-', 'an id as it is stays');
select is(pg_temp.held(322) || ',' || pg_temp.held(323), 'tag_58|-,shelf_a4_2x7|-', 'an id typed with capitals, spaces and signs is that id');
select is(pg_temp.held(521), 'tag_80|-', 'on a group too');
select is(pg_temp.held(324) || ',' || pg_temp.held(325), '-|Big red label,-|Big red label',
  'a text no format matches is cleared and kept as typed, on each item that held it');
select is(pg_temp.held(522), '-|roll 62mm', 'on a group too');
select is(pg_temp.held(326), '-|-', 'an item with no format has none and lost none');

select * from finish();
rollback;
