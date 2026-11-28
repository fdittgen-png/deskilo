-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- (an item's or a group's label_template that names no format is cleared; its text is kept in label_template_lost
-- and listed in this migration's notices, so nothing an owner typed is dropped)
-- apps: additive
--
-- #4523 (STK-17) -- label formats are governed ids. An item or a group names one of the formats the app prints
-- (`lib/features/stock/domain/label_formats.dart`; `label_format_parity_test` holds the two lists together), never
-- free text:
--   * `label_formats` (key, medium, min_roll_mm): the ids the server accepts, readable by every member.
--   * `label_template` on `services` and `item_groups` takes only one of them: any other is refused
--     (DKL02 label_format) by the trigger `label_format_guard`, whichever save writes it.
--   * the upgrade: a value written before that matches an id (case, spaces and signs aside) keeps that id; any other
--     is cleared, its text kept in `label_template_lost` and named in a notice per item and group. Choosing a format
--     again clears the mark.
--   * `stock_label_items_v1(workspace, items)`: for who may read the stock, where labels are on (stockLabels), what
--     the labels of the items print: name, the gross price of the unit it sells by as the till sells it
--     (item_unit_price), that unit and its factor to the stock unit, the format in force (its own, else its group's)
--     and the text that was lost, and the item's codes (GTIN first).
-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('stockLabels', 'stockManagement', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- audience: all row readers (the formats a business may print are the same for every business)
create table public.label_formats (
  key text primary key check (key ~ '^[a-z0-9_]{1,40}$'),
  medium text not null check (medium in ('a4_sheet', 'thermal_roll')),
  min_roll_mm int not null default 0 check (min_roll_mm between 0 and 120),
  sort_order int not null
);
select public.ensure_system_columns('label_formats');
insert into public.label_formats (key, medium, min_roll_mm, sort_order) values
  ('shelf_a4_2x7', 'a4_sheet', 0, 10),
  ('shelf_a4_3x8', 'a4_sheet', 0, 20),
  ('tag_58', 'thermal_roll', 58, 30),
  ('tag_80', 'thermal_roll', 80, 40);
alter table public.label_formats enable row level security;
revoke all on public.label_formats from public, anon, authenticated;
grant select on public.label_formats to authenticated;
create policy label_formats_read on public.label_formats for select to authenticated using (true);
create policy mcp_delegated_deny on public.label_formats as restrictive for all to authenticated
  using (not public.mcp_is_delegated()) with check (not public.mcp_is_delegated());
create policy personal_native_session on public.label_formats as restrictive for all to public
  using ((select public.personal_native_session()))
  with check ((select public.personal_native_session()));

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

-- ── what the labels of some items print ──
create or replace function public.stock_label_items_v1(p_workspace_id uuid, p_item_ids uuid[])
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_out jsonb := '[]'::jsonb;
  s public.services;
  v_eff jsonb;
  v_unit text;
  v_price bigint;
  v_lost text;
begin
  perform public.command_actor(p_workspace_id, 'viewStock', 'stockLabels',
    'only who may read the stock prints its labels', 'labels are not printed in this business');
  if coalesce(cardinality(p_item_ids), 0) > 500 then
    perform public.refuse('DKL02', '{"reason": "too_many"}'::jsonb, 'at most 500 items print in one go');
  end if;
  for s in
    select x.* from public.services x
     where x.workspace_id = p_workspace_id and x.id = any (coalesce(p_item_ids, array[]::uuid[]))
     order by x.name, x.id
  loop
    v_eff := public.item_effective_core(s.id) -> 'parameters';
    v_unit := nullif(v_eff #>> '{default_sale_unit,value}', '');
    begin
      v_price := public.item_unit_price(p_workspace_id, s.id, coalesce(v_unit, s.inventory_unit));
    exception when sqlstate 'DKG02' then
      -- handled: the sale unit has no conversion; the label prints the stock unit's price
      v_unit := null;
      v_price := s.price_cents;
    end;
    v_lost := s.label_template_lost;
    if v_lost is null and s.label_template is null and s.group_id is not null then
      select coalesce(n.label_template_lost, case when n.label_template is null then q.label_template_lost end) into v_lost
        from public.item_groups n left join public.item_groups q on q.id = n.parent_id
       where n.id = s.group_id;
    end if;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'item_id', s.id,
      'name', s.name,
      'price_minor', v_price,
      'inventory_unit', s.inventory_unit,
      'sale_unit', v_unit,
      'sale_factor_num', case when v_unit is not null then (v_eff #>> '{default_sale_factor_num,value}')::bigint end,
      'sale_factor_den', case when v_unit is not null then (v_eff #>> '{default_sale_factor_den,value}')::bigint end,
      'format', v_eff #>> '{label_template,value}',
      'format_lost', v_lost,
      'codes', coalesce((select jsonb_agg(jsonb_build_object('kind', c.kind, 'code', c.code) order by (c.kind <> 'gtin'), c.created_datetime, c.id)
                           from public.item_codes c where c.workspace_id = p_workspace_id and c.item_id = s.id and c.variant_id is null), '[]'::jsonb)));
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.stock_label_items_v1(uuid, uuid[]) from public, anon;
grant execute on function public.stock_label_items_v1(uuid, uuid[]) to authenticated;

select public.set_deskilo_schema_version(1008);
