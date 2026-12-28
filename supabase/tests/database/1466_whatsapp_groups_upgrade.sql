-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The link each business has becomes its marked WhatsApp group, for everybody and in use; none is lost, also not one that is no whole
-- invitation. Rolled back.
begin;
select plan(5);
-- the rows as they stood before 1466: a link in the column and no group
alter table public.workspaces disable trigger workspaces_whatsapp_group_first;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000569600001', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'wa-up@example.org', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, whatsapp_group)
select format('00000000-0000-4000-8000-%s', lpad((569600100 + x.n)::text, 12, '0'))::uuid, x.name, 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-000569600001', x.link
  from (values (1, 'One', 'https://chat.whatsapp.com/OldCode001'), (2, 'Two', 'https://chat.whatsapp.com/'), (3, 'Three', ''),
               (4, 'Four', 'https://chat.whatsapp.com/OldCode004?utm=news')) x(n, name, link);
alter table public.workspaces enable trigger workspaces_whatsapp_group_first;
create temp table before_upgrade as select id, whatsapp_group from public.workspaces where id::text like '%0005696001__';

-- BEGIN UPGRADE 1466_whatsapp_groups.sql
-- every link that is there becomes the marked group, as it stands: one that would not pass the full check is kept, shown to older apps
-- as before, and named to those who manage the groups (link_ok)
insert into public.workspace_whatsapp_groups (workspace_id, name, link, older_apps)
select w.id, coalesce(nullif(left(btrim(w.name), 80), ''), 'WhatsApp'), w.whatsapp_group, true
  from public.workspaces w
 where w.whatsapp_group <> '' and not exists (select 1 from public.workspace_whatsapp_groups g where g.workspace_id = w.id and g.older_apps);
-- END UPGRADE

select is((select string_agg(g.name || ' ' || g.link || ' ' || g.audience || ' ' || g.in_use || ' ' || g.older_apps, ', ' order by g.workspace_id)
             from public.workspace_whatsapp_groups g join before_upgrade b on b.id = g.workspace_id),
  'One https://chat.whatsapp.com/OldCode001 everybody true true, Two https://chat.whatsapp.com/ everybody true true, Four https://chat.whatsapp.com/OldCode004?utm=news everybody true true',
  'every link is the marked group of its business, as it stood');
select is((select count(*)::int from public.workspaces w join before_upgrade b on b.id = w.id where w.whatsapp_group is distinct from b.whatsapp_group), 0,
  'older apps read what they read before');
select is((select string_agg(public.whatsapp_link_ok(g.link)::text, ',' order by g.workspace_id) from public.workspace_whatsapp_groups g join before_upgrade b on b.id = g.workspace_id),
  'true,false,false', 'a link that is no whole invitation is named as such');
update public.workspaces w set address = '1 rue Haute', whatsapp_group = b.whatsapp_group from before_upgrade b where b.id = w.id;
select is((select count(*)::int from public.workspaces w join before_upgrade b on b.id = w.id where w.whatsapp_group = b.whatsapp_group and w.address = '1 rue Haute'), 4,
  'a page that sends such a link back with another setting is not refused');
select is((select count(*)::int from public.workspace_whatsapp_groups g join before_upgrade b on b.id = g.workspace_id), 3, 'and makes no second group');
select * from finish();
rollback;
