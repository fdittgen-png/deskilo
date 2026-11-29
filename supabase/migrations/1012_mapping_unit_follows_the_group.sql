-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one reader added; stock_replenishment_v1 and create_replenishment_draft_v1 patched at asserted anchors; no stored value moves)
--
-- #4479 -- a supplier article without a unit of its own is bought in the unit its item's group buys the item in, as the order form already
-- starts a line (the app reads the same values). Until now the "What to order" list read such an article as the item's own unit and the
-- draft order it creates did too, so the list, the draft and the order form disagreed once an item's group had a purchase unit.
--   * supplier_mapping_unit(workspace, item, mapping unit): the article's own unit, else the purchase unit the item is in force with
--     (its own, its sub-group's, its group's: item_group_unit_values, 0992) while that unit has a factor to the inventory unit, else null
--     (the item's own unit).
--   * stock_replenishment_v1 reads the article's unit through it and converts with the one conversion rule (unit_factor, 0992): an
--     article's own unit as before (the item's factor), a group's unit by the group's factor.
--   * create_replenishment_draft_v1 writes the same unit on the draft order's line.
-- An article with a unit of its own, or an item whose group names none, is read exactly as before.

create or replace function public.supplier_mapping_unit(p_workspace_id uuid, p_item_id uuid, p_mapping_unit text)
returns text language sql stable security definer set search_path = public as $fn$
  select case
    when p_mapping_unit is not null then p_mapping_unit
    else (select g.purchase_unit from public.item_group_unit_values(p_item_id) g
           where g.purchase_unit is not null and g.purchase_num is not null
             and exists (select 1 from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id))
  end;
$fn$;
revoke execute on function public.supplier_mapping_unit(uuid, uuid, text) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language plpgsql as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    perform public.refuse('DKG11', jsonb_build_object('field', left(p_old, 60), 'reason', 'anchor_missing'), '1012: anchor not found exactly once');
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare
  v_list text := pg_get_functiondef('public.stock_replenishment_v1(uuid, uuid)'::regprocedure);
  v_draft text := pg_get_functiondef('public.create_replenishment_draft_v1(uuid, uuid, uuid, jsonb)'::regprocedure);
begin
  -- the list: the article's unit, then the group's, converted by the one rule
  v_list := pg_temp.anchor_replace(v_list,
    $a$m.supplier_id, m.article_ref, m.purchase_unit,
             case when m.id is null then null
                  when m.purchase_unit is null then r.proposed
                  else ceil(r.proposed * f.den / f.num) end as quantity,$a$,
    $a$m.supplier_id, m.article_ref, eff.unit as purchase_unit,
             case when m.id is null then null
                  when eff.unit is null or f.num is null then r.proposed
                  else ceil(r.proposed * f.den / f.num) end as quantity,$a$);
  v_list := pg_temp.anchor_replace(v_list,
    $a$left join lateral (select u.factor_num as num, u.factor_den as den from public.item_units u
                            where u.item_id = r.item_id and u.unit = m.purchase_unit) f on true$a$,
    $a$left join lateral (select public.supplier_mapping_unit(p_workspace_id, r.item_id, m.purchase_unit) as unit) eff on true
        left join lateral (select x.num, x.den from public.unit_factor(p_workspace_id, r.item_id, eff.unit, r.unit) x) f on true$a$);
  execute v_list;
  -- the draft order: the same unit on the line
  v_draft := pg_temp.anchor_replace(v_draft,
    $a$'unit', coalesce(v_m.purchase_unit, v_unit), 'unit_price_cents', 0));$a$,
    $a$'unit', coalesce(public.supplier_mapping_unit(p_workspace_id, v_item, v_m.purchase_unit), v_unit), 'unit_price_cents', 0));$a$);
  execute v_draft;
end
$patch$;

select public.set_deskilo_schema_version(1012);
