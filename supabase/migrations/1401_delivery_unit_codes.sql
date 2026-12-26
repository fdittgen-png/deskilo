-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one column, one table, two keys on an order and on the facts of a delivery, and unit_codes on a delivered line. No
--  signature changes. An app of the last release delivers as before; only where a customer's code asks for one on each unit,
--  which nobody can switch on from that app, a delivery without them is refused with the code of a refused pick.)
--
-- The customer's code on each unit: what a customer wants to read on every unit it receives.
--
--   * A customer's preferred code may ask for it (customer_item_codes.per_unit).
--   * A delivered line then names as many codes as it delivers units (unit_codes), and nothing moves without them.
--   * They stand on their delivery (goods_delivery_line_codes). They are the customer's own numbering: any text, never one of
--     our codes (item_codes) or tags (stock_tags), and nothing looks one up.
--   * An order and the facts of a delivery say how many codes a line needs and which ones left.
-- Refusals: DKG11 at the field per_unit (needs_preferred); DKJ10 with the line, the place of the code in its list (pick) and
-- one of the reasons unit_codes_not_asked, unit_codes_malformed, unit_codes_not_whole, unit_codes_count, unit_code_empty,
-- unit_code_too_long and unit_code_twice.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- ── a code may ask for one on each unit ─────────────────────────────────────────────────────────────────────────────
-- audience: all row readers
alter table public.customer_item_codes
  add column per_unit boolean not null default false,
  -- only the preferred code is looked up for a line: on another one the question would never be asked
  add constraint customer_item_codes_per_unit check (not per_unit or preferred);
comment on column public.customer_item_codes.per_unit is
  'Each unit delivered to this customer bears a code of its own, which the delivery names.';

-- save_customer_item_code_v1: takes per_unit; left out it stays as it was
do $patch$
declare
  v_def text := pg_get_functiondef('public.save_customer_item_code_v1(uuid, uuid, integer, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  v_active boolean;$o$, $n$  v_active boolean;
  v_per_unit boolean;$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_active := public.stock_config_bool(p_code, 'active', 'active', coalesce(v_old.active, true));$o$,
    $n$  v_active := public.stock_config_bool(p_code, 'active', 'active', coalesce(v_old.active, true));
  v_per_unit := public.stock_config_bool(p_code, 'per_unit', 'per_unit', coalesce(v_old.per_unit, false));$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  if v_preferred and v_active and exists ($o$,
    $n$  -- only the preferred code is looked up for a line, so only that one can ask for a code on each unit
  if v_per_unit and not v_preferred then perform public.stock_config_refuse('per_unit', 'needs_preferred'); end if;
  if v_preferred and v_active and exists ($n$);
  v_def := pg_temp.anchor_replace(v_def, $o$variant_id, unit, code, kind, preferred, active)$o$,
    $n$variant_id, unit, code, kind, preferred, active, per_unit)$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$v_text, v_kind, v_preferred, v_active)$o$, $n$v_text, v_kind, v_preferred, v_active, v_per_unit)$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$preferred = v_preferred, active = v_active,$o$,
    $n$preferred = v_preferred, active = v_active, per_unit = v_per_unit,$n$);
  if v_def is null then
    raise exception '1401: a save_customer_item_code_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- customer_item_codes_v1: says it
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.customer_item_codes_v1(uuid, uuid, uuid)'::regprocedure),
    $o$'preferred', c.preferred, 'active', c.active,$o$, $n$'preferred', c.preferred, 'per_unit', c.per_unit, 'active', c.active,$n$);
  if v_def is null then
    raise exception '1401: the customer_item_codes_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── the codes of the units delivered ────────────────────────────────────────────────────────────────────────────────
-- what the table below refers to: a code stands on a line of its own delivery, never of another one
alter table public.goods_delivery_lines add constraint goods_delivery_lines_delivery_id_id_key unique (delivery_id, id);

create table public.goods_delivery_line_codes (
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  delivery_id uuid not null,
  delivery_line_id uuid not null,
  -- 1, 2, 3 ... as they were read
  position integer not null check (position >= 1),
  code text not null check (code = btrim(code) and char_length(code) between 1 and 96),
  primary key (delivery_line_id, position),
  constraint goods_delivery_line_codes_once unique (delivery_id, code),
  foreign key (workspace_id, delivery_id) references public.goods_deliveries (workspace_id, id) on delete cascade,
  foreign key (delivery_id, delivery_line_id) references public.goods_delivery_lines (delivery_id, id) on delete cascade
);
select public.ensure_system_columns('goods_delivery_line_codes');
-- read as the delivered lines are (goods_delivery_lines_select: issueInvoices or viewFinances); only the delivery writes
select public.ensure_table_guards('public.goods_delivery_line_codes', array['issueInvoices', 'viewFinances'], null);
comment on table public.goods_delivery_line_codes is
  'The customer''s own code of each unit a delivered line took. A record of the delivery: no code or tag of the business, and nothing looks one up.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('goods_delivery_line_codes', null);
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1401);
