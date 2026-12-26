-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table, three functions the app calls, and two keys on the revisions of an order, line_customer_code and
--  line_customer_code_frozen, which are there only while the feature is on. No signature changes: an app of the last release
--  reads and writes as before.)
--
-- A customer's own codes: what a customer calls our items finds them on an order, and stands on what the customer receives.
--
--   * customer_item_codes: per customer a code of an item, a variant or a unit. It never becomes one of our own codes
--     (item_codes) or tags (stock_tags).
--   * save_customer_item_code_v1 makes or edits one, customer_item_codes_v1 lists those of a customer or of an item.
--   * customer_item_code_resolve_v1 says what a scanned or typed code means on an order for a customer.
--   * An order names the customer's preferred code of each goods line, frozen when it is confirmed.
-- Who may: reading them, whoever may read the customers, by item too; saving one, whoever configures the stock (manageStock, as
-- for a supplier's article number) and may read the customers; asking what a code means, whoever may write an order.
-- Refusals: DKN01 not allowed; DKG01 the function or the stock is switched off; DKG04 no such code; DKG10 the code changed
-- since it was read; DKG07 the request id was used for something else; DKG11 with the field and the reason; for a code that fits
-- two articles also articles, both of them with their names.

-- ── the codes ───────────────────────────────────────────────────────────────────────────────────────────────────────
create table public.customer_item_codes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  customer_id uuid not null,
  item_id uuid not null,
  variant_id uuid,
  -- null: the item's inventory unit; else one of its package units
  unit text,
  code text not null check (code = btrim(code) and char_length(code) between 1 and 96),
  kind text not null check (kind in ('barcode', 'rfid', 'reference')),
  preferred boolean not null default false,
  active boolean not null default true,
  revision integer not null default 1 check (revision >= 1),
  -- as stock_tag_normalize leaves a tag's code: a reader's spaces and small letters never make a second one
  constraint customer_item_codes_rfid check (kind <> 'rfid' or code ~ '^[0-9A-F]+$'),
  -- also for a code no longer used: what it meant on an older order stays readable
  constraint customer_item_codes_once unique (customer_id, kind, code),
  foreign key (workspace_id, customer_id) references public.members (workspace_id, id) on delete cascade,
  foreign key (workspace_id, item_id) references public.services (workspace_id, id) on delete cascade,
  foreign key (item_id, variant_id) references public.item_variants (item_id, id) on delete cascade,
  foreign key (item_id, unit) references public.item_units (item_id, unit)
);
select public.ensure_system_columns('customer_item_codes');
select public.ensure_table_guards('public.customer_item_codes',
  array['manageBillingCustomers', 'issueInvoices', 'viewFinances']); -- the rights of billing_customers_readable
create unique index customer_item_codes_preferred on public.customer_item_codes (customer_id, item_id, variant_id, unit)
  nulls not distinct where preferred and active;
create index customer_item_codes_item on public.customer_item_codes (workspace_id, item_id);
comment on table public.customer_item_codes is
  'What a customer calls an item, a variant or a unit of the business. Never one of the business''s own codes or tags.';
comment on column public.customer_item_codes.kind is
  'barcode and reference are compared exactly; rfid is kept without separators and in capitals, as the tags are.';
comment on column public.customer_item_codes.preferred is
  'The code an order names for this item, variant and unit: at most one in use per customer.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('customer_item_codes', null);
-- END EXPORT TABLE ROWS

-- Whether the business uses its customers' codes: the function is on (it stands under the customers) and so is the stock,
-- the second one it needs; the registry names one parent only.
create function public.customer_item_codes_on(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.feature_effective(p_workspace_id, 'customerItemCodes') is true
     and public.feature_effective(p_workspace_id, 'stockManagement') is true
$fn$;
revoke execute on function public.customer_item_codes_on(uuid) from public, anon, authenticated;

-- the id [p_key] of what is saved, [p_default] without the key; refused when it is no id
create function public.customer_item_code_id(p_code jsonb, p_key text, p_default uuid)
returns uuid language plpgsql immutable set search_path = public as $fn$
begin
  if not (p_code ? p_key) then return p_default; end if;
  return nullif(p_code ->> p_key, '')::uuid;
exception when invalid_text_representation then
  perform public.stock_config_refuse(p_key, 'malformed');
  return null;
end;
$fn$;
revoke execute on function public.customer_item_code_id(jsonb, text, uuid) from public, anon, authenticated;

-- Makes a customer's code (without an id) or edits one: a key that is left out keeps its value. The customer's row is the
-- lock, so that two saves for one customer take turns and the second one is refused by name.
create function public.save_customer_item_code_v1(p_workspace_id uuid, p_code_id uuid, p_expected_revision integer,
                                                  p_request_id uuid, p_code jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_old public.customer_item_codes;
  v_customer uuid;
  v_item uuid;
  v_variant uuid;
  v_unit text;
  v_kind text;
  v_text text;
  v_preferred boolean;
  v_active boolean;
  v_id uuid;
  v_revision integer;
  v_result jsonb;
begin
  perform public.stock_config_actor(p_workspace_id);
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'a customer''s code is saved by whoever may read the customers too' using errcode = 'DKN01';
  end if;
  if not public.customer_item_codes_on(p_workspace_id) then
    raise exception 'the codes of customers are off in this business' using errcode = 'DKG01';
  end if;
  if p_request_id is null or coalesce(jsonb_typeof(p_code), '') <> 'object'
     or (p_code_id is null) <> (p_expected_revision is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('customer_item_code_save|' || coalesce(p_code_id::text, '') || '|'
                  || coalesce(p_expected_revision::text, '') || '|' || p_code::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_item_code_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if p_code_id is not null then
    select * into v_old from public.customer_item_codes c
     where c.id = p_code_id and c.workspace_id = p_workspace_id for update;
    if v_old.id is null then raise exception 'not a customer''s code of this business' using errcode = 'DKG04'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'this code changed since it was read' using errcode = 'DKG10';
    end if;
  end if;
  v_customer := public.customer_item_code_id(p_code, 'customer_id', v_old.customer_id);
  v_item := public.customer_item_code_id(p_code, 'item_id', v_old.item_id);
  v_variant := public.customer_item_code_id(p_code, 'variant_id', v_old.variant_id);
  v_unit := case when p_code ? 'unit' then nullif(btrim(coalesce(p_code ->> 'unit', '')), '') else v_old.unit end;
  v_kind := coalesce(p_code ->> 'kind', v_old.kind, 'barcode');
  v_text := btrim(coalesce(p_code ->> 'code', v_old.code, ''));
  v_preferred := public.stock_config_bool(p_code, 'preferred', 'preferred', coalesce(v_old.preferred, false));
  v_active := public.stock_config_bool(p_code, 'active', 'active', coalesce(v_old.active, true));

  -- a customer put away since keeps the codes it has, and they can still be corrected; it gets no new one
  perform 1 from public.members m
   where m.id = v_customer and m.workspace_id = p_workspace_id
     and (m.status = 'customer' or m.id is not distinct from v_old.customer_id) for no key update;
  if not found then perform public.stock_config_refuse('customer_id', 'unknown_reference'); end if;
  if v_item is null or not exists (select 1 from public.services s where s.id = v_item and s.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('item_id', 'item_foreign');
  end if;
  if v_variant is not null and not exists (select 1 from public.item_variants x
       where x.id = v_variant and x.item_id = v_item and x.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('variant_id', 'variant_unknown');
  end if;
  if v_unit is not null and not exists (select 1 from public.item_units u where u.item_id = v_item and u.unit = v_unit) then
    perform public.stock_config_refuse('unit', 'unit_not_of_item');
  end if;
  if v_kind not in ('barcode', 'rfid', 'reference') then perform public.stock_config_refuse('kind', 'unknown'); end if;
  if v_kind = 'rfid' then v_text := coalesce(public.stock_tag_normalize(v_text), ''); end if;
  if char_length(v_text) not between 1 and 96 then perform public.stock_config_refuse('code', 'code_malformed'); end if;
  if exists (select 1 from public.customer_item_codes c where c.customer_id = v_customer and c.kind = v_kind and c.code = v_text
              and c.id is distinct from p_code_id) then
    perform public.stock_config_refuse('code', 'code_duplicate');
  end if;
  if v_preferred and v_active and exists (select 1 from public.customer_item_codes c
       where c.customer_id = v_customer and c.item_id = v_item and c.variant_id is not distinct from v_variant
         and c.unit is not distinct from v_unit and c.preferred and c.active and c.id is distinct from p_code_id) then
    perform public.stock_config_refuse('preferred', 'preferred_twice');
  end if;

  if p_code_id is null then
    insert into public.customer_item_codes (workspace_id, customer_id, item_id, variant_id, unit, code, kind, preferred, active)
    values (p_workspace_id, v_customer, v_item, v_variant, v_unit, v_text, v_kind, v_preferred, v_active)
    returning id, revision into v_id, v_revision;
  else
    update public.customer_item_codes
       set customer_id = v_customer, item_id = v_item, variant_id = v_variant, unit = v_unit, code = v_text, kind = v_kind,
           preferred = v_preferred, active = v_active, revision = revision + 1
     where id = p_code_id returning id, revision into v_id, v_revision;
  end if;
  v_result := jsonb_build_object('code_id', v_id, 'revision', v_revision, 'replayed', false);
  perform public.request_finish(p_workspace_id, p_request_id, 'customer_item_code_save', v_digest, v_result);
  return v_result;
end;
$fn$;
revoke execute on function public.save_customer_item_code_v1(uuid, uuid, integer, uuid, jsonb) from public, anon;
grant execute on function public.save_customer_item_code_v1(uuid, uuid, integer, uuid, jsonb) to authenticated, service_role;

-- The codes of one customer or of one item, also those no longer used, with the names a card shows. For whoever may read the
-- customers, by item too: the answer names them, so the right to see the stock does not open it.
create function public.customer_item_codes_v1(p_workspace_id uuid, p_customer_id uuid default null, p_item_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'not allowed to read the codes of customers' using errcode = 'DKN01';
  end if;
  if not public.customer_item_codes_on(p_workspace_id) then
    raise exception 'the codes of customers are off in this business' using errcode = 'DKG01';
  end if;
  if (p_customer_id is null) = (p_item_id is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', c.id, 'customer', jsonb_build_object('id', c.customer_id, 'name', n.name),
             'item', jsonb_build_object('id', s.id, 'name', s.name, 'unit', s.inventory_unit, 'active', s.active),
             'variant', case when x.id is not null then
               jsonb_build_object('id', x.id, 'label', x.canonical, 'active', x.active) end,
             'unit', c.unit, 'code', c.code, 'kind', c.kind, 'preferred', c.preferred, 'active', c.active,
             'revision', c.revision)
           order by lower(n.name), c.customer_id, not c.active, not c.preferred, c.code collate "C", c.kind)
      from public.customer_item_codes c
      join public.services s on s.id = c.item_id
      left join public.item_variants x on x.id = c.variant_id
      left join public.billing_parties b on b.member_id = c.customer_id
     cross join lateral (select coalesce(nullif(btrim(b.company), ''),
                                         btrim(concat_ws(' ', b.first_name, b.last_name)), '') as name) n
     where c.workspace_id = p_workspace_id
       and (c.customer_id = p_customer_id or c.item_id = p_item_id)), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.customer_item_codes_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.customer_item_codes_v1(uuid, uuid, uuid) to authenticated, service_role;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- save_stock_item_v1: a unit a customer's code names stays with its item, as one a supplier's article names does; without
-- this the save would end in the foreign key's own message
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.save_stock_item_v1(uuid, uuid, integer, uuid, jsonb)'::regprocedure),
    $o$  select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'kind', c.kind, 'unit', c.unit, 'variant_id', c.variant_id)), '[]'::jsonb)$o$,
    $n$  if v_units_given and exists (select 1 from public.customer_item_codes cc
        where cc.item_id = p_item_id and cc.unit is not null and not (cc.unit = any (v_seen))) then
    perform public.stock_config_refuse('units', 'unit_in_use');
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'kind', c.kind, 'unit', c.unit, 'variant_id', c.variant_id)), '[]'::jsonb)$n$);
  if v_def is null then
    raise exception '1399: the save_stock_item_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── what a code means on an order ───────────────────────────────────────────────────────────────────────────────────
-- What a scanned or typed code means on a quote or an order for a customer: our own code of an item, a variant or a unit,
-- then a tag in force, then the customer's codes. matched_by says which: own_code, gtin, unit_code, tag, sgtin (a tag that
-- carries the number of our barcode) or customer_code. Nothing is said about places, lots or quantities.
--
-- The order of our own codes and tags is written twice: here and in stock_resolve_code_v1, which answers the stock's screens
-- (places and lots too) and asks for the right to see the stock. Whoever changes one of them reads the other.
--
-- An item or a variant no longer used is passed over, and so is the tag of a place: the code may still be the customer's.
create function public.customer_item_code_resolve_v1(p_workspace_id uuid, p_customer_id uuid, p_code text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_code text := btrim(coalesce(p_code, ''));
  -- the code as a tag has it; null when it cannot be one
  v_norm text := public.stock_tag_normalize(p_code);
  -- the same only where the business uses tags: a customer's RFID code is found without them
  v_tag text;
  v_gtin text;
  v_articles jsonb;
begin
  -- the right of whoever saves the draft of a quote or an order (issuing_member), for businesses that write only quotes too
  perform public.command_actor(p_workspace_id, 'issueInvoices', null, 'not allowed to write orders');
  if not public.customer_item_codes_on(p_workspace_id) then
    raise exception 'the codes of customers are off in this business' using errcode = 'DKG01';
  end if;
  if not exists (select 1 from public.members m where m.id = p_customer_id and m.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('customer_id', 'unknown_reference');
  end if;
  v_tag := case when public.feature_effective(p_workspace_id, 'stockTags') then v_norm end;
  v_gtin := public.stock_sgtin96_decode(v_tag) ->> 'gtin14';

  with hits as (
    select 1 as step, c.item_id, c.variant_id, c.unit,
           case when c.unit is not null then 'unit_code' when c.kind = 'gtin' then 'gtin' else 'own_code' end as matched_by
      from public.item_codes c where c.workspace_id = p_workspace_id and c.code = v_code
    union all
    -- the same trade number in another length
    select 2, c.item_id, c.variant_id, c.unit, case when c.unit is not null then 'unit_code' else 'gtin' end
      from public.item_codes c
     where v_code ~ '^[0-9]{8,14}$' and public.stock_gtin_valid(v_code)
       and c.workspace_id = p_workspace_id and c.kind = 'gtin' and lpad(c.code, 14, '0') = lpad(v_code, 14, '0')
    union all
    select 3, g.item_id, coalesce(g.variant_id, l.variant_id, u.variant_id), g.unit_code, 'tag'
      from public.stock_tags g
      left join public.stock_lots l on l.id = g.lot_id
      left join public.stock_tagged_units u on u.id = g.piece_id
     where g.workspace_id = p_workspace_id and g.code = v_tag and g.state = 'active' and g.owner_kind <> 'place'
    union all
    select 4, c.item_id, c.variant_id, c.unit, 'sgtin'
      from public.item_codes c
     where c.workspace_id = p_workspace_id and c.kind = 'gtin' and lpad(c.code, 14, '0') = v_gtin
    union all
    select 5, c.item_id, c.variant_id, c.unit, 'customer_code'
      from public.customer_item_codes c
     where c.workspace_id = p_workspace_id and c.customer_id = p_customer_id and c.active
       and c.code = case when c.kind = 'rfid' then v_norm else v_code end
  ), known as (
    select distinct h.step, h.matched_by, s.name, x.canonical, h.unit, jsonb_strip_nulls(jsonb_build_object(
             'kind', case when x.id is null then 'item' else 'variant' end, 'matched_by', h.matched_by, 'code', v_code,
             'item', jsonb_build_object('id', s.id, 'name', s.name, 'unit', s.inventory_unit),
             'variant', case when x.id is not null then jsonb_build_object('id', x.id, 'label', x.canonical) end,
             'unit', case when h.unit is not null then
               jsonb_build_object('unit', h.unit, 'factor_num', u.factor_num, 'factor_den', u.factor_den) end)) as answer
      from hits h
      join public.services s on s.id = h.item_id and s.active
      left join public.item_variants x on x.id = h.variant_id
      left join public.item_units u on u.item_id = h.item_id and u.unit = h.unit
     where h.variant_id is null or x.active
  )
  select jsonb_agg(k.answer order by lower(k.name), k.canonical nulls first, k.unit nulls first) into v_articles
    from known k where k.step = (select min(step) from known);

  if v_articles is null then
    return jsonb_build_object('kind', 'unknown', 'matched_by', null, 'code', v_code);
  end if;
  -- the same characters under two kinds of code, for two articles or two units: whoever writes the order says which
  if jsonb_array_length(v_articles) > 1 then
    perform public.refuse('DKG11', jsonb_build_object('field', 'code', 'reason', 'code_duplicate', 'articles',
        (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('item_id', a #> '{item,id}', 'name', a #> '{item,name}',
                  'variant_id', a #> '{variant,id}', 'variant', a #> '{variant,label}', 'unit', a #> '{unit,unit}')) order by i)
           from jsonb_array_elements(v_articles) with ordinality t(a, i))),
      format('the code %s stands for several articles', v_code));
  end if;
  return v_articles -> 0;
end;
$fn$;
revoke execute on function public.customer_item_code_resolve_v1(uuid, uuid, text) from public, anon;
grant execute on function public.customer_item_code_resolve_v1(uuid, uuid, text) to authenticated, service_role;

-- ── the code on an order ────────────────────────────────────────────────────────────────────────────────────────────
-- the customer's preferred code of each goods line of [p_lines], by line: the one of the line's unit, else the one without a
-- unit; a line without any has no entry
create function public.document_lines_customer_code(p_workspace_id uuid, p_customer_id uuid, p_lines jsonb)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_object_agg(e ->> 'line_id', x.code), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
   cross join lateral (
      select jsonb_build_object('code', c.code, 'kind', c.kind) as code
        from public.customer_item_codes c
       where c.workspace_id = p_workspace_id and c.customer_id = p_customer_id and c.preferred and c.active
         and c.item_id::text = e ->> 'item_id' and c.variant_id::text is not distinct from nullif(e ->> 'variant_id', '')
         and (c.unit is null or c.unit = e #>> '{unit,code}')
       order by c.unit nulls last limit 1) x
   where e ->> 'supply' = 'goods' and coalesce(e ->> 'line_id', '') <> ''
$fn$;
revoke execute on function public.document_lines_customer_code(uuid, uuid, jsonb) from public, anon, authenticated;

-- The keys line_customer_code and line_customer_code_frozen of a revision: what its confirmation froze, and on a draft what
-- the codes say today. Switched off there are no such keys, and a revision confirmed without them never gets any: the
-- customer's confirmation did not carry a code either.
create function public.customer_order_line_customer_code(o public.customer_orders, r public.customer_order_revisions)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select case when not public.customer_item_codes_on(o.workspace_id) then '{}'::jsonb
              when r.frozen ? 'line_customer_code' then
                jsonb_build_object('line_customer_code', r.frozen -> 'line_customer_code', 'line_customer_code_frozen', true)
              when r.status <> 'draft' then '{}'::jsonb
              else jsonb_build_object('line_customer_code',
                                      public.document_lines_customer_code(o.workspace_id, o.subject_member_id, r.lines),
                                      'line_customer_code_frozen', false) end
$fn$;
revoke execute on function public.customer_order_line_customer_code(public.customer_orders, public.customer_order_revisions)
  from public, anon, authenticated;

-- customer_order_json: the customer's code of each line, on its revision. Stated whole from its live definition, which
-- carries what was patched into it since (1347 and 1397).
-- restates 1338: 2 of 78 lines change
CREATE OR REPLACE FUNCTION public.customer_order_json(o customer_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'order_id', o.id, 'subject_id', o.subject_member_id, 'reference', o.reference, 'status', o.status,
    'origin_quote_id', o.origin_quote_id,
    -- what kind the order is, and the order or the project it names
    'order_type', o.order_type,
    'returns_order_id', o.returns_order_id,
    'returns_order_reference', (select r.reference from public.customer_orders r where r.id = o.returns_order_id),
    'project_id', o.project_id,
    'project_title', (select p.title from public.freelance_projects p
                       where p.workspace_id = o.workspace_id and p.id = o.project_id),
    'origin_quote_reference', (select q.reference from public.customer_quotes q where q.id = o.origin_quote_id),
    'cancelled_at', o.cancelled_at, 'cancel_reason', o.cancel_reason,
    -- the closed rest: when, why, by which revision, and what was ordered and delivered (both empty over several units)
    'closed', case when o.closed_at is not null then jsonb_build_object(
      'at', o.closed_at, 'reason', o.close_reason, 'revision', o.closed_revision,
      'ordered', trim_scale(o.closed_ordered)::text, 'delivered', trim_scale(o.closed_delivered)::text) end,
    -- a confirmed order whose amendment is open: the confirmed revision still holds, the change waits
    'has_open_change', o.status = 'confirmed' and exists (
      select 1 from public.customer_order_revisions d where d.order_id = o.id and d.status = 'draft'),
    'created_at', o.created_datetime,
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'ordered_on', r.ordered_on, 'requested_on', r.requested_on,
        'buyer_reference', r.buyer_reference, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'header', r.header,
        -- the goods go to another country than the customer's, while the VAT stays the customer's
        'tax_place_warning', public.document_tax_place_warning(r.header, r.lines),
        'currency', public.customer_order_revision_currency(r),
        'lines', case when r.status = 'confirmed' then r.frozen -> 'lines' else r.lines end,
        -- each line's number by its identity (a confirmed revision's lines are the frozen ones, which carry none)
        'line_numbers', public.document_line_numbers(r.lines),
        -- where each line came from: its quote and the quote's own line, whatever the order's number
        'line_origins', public.customer_order_line_origins(o, r.lines),
        -- each line's day wanted and ship day, and where each comes from
        'line_dates', public.customer_order_line_dates(o, r),
        -- where each line's price comes from, its list price and the percentage taken off it
        'line_prices', public.document_line_prices(r.lines),
        -- the address of each line that says its own
        'line_addresses', public.document_line_addresses(r.lines),
        -- the draft's lines whose price the customer accepted, which no save works out again
        'accepted_lines', case when r.status = 'draft'
          then public.document_lines_accepted(o.workspace_id, r.lines, o.returns_order_id::text, o.id,
                                              public.customer_order_revision_currency(r)) else '[]'::jsonb end,
        -- what a draft still misses, by the names a refusal uses
        'missing', case when r.status = 'draft' then to_jsonb(public.document_lines_missing(r.workspace_id, r.lines)) else '[]'::jsonb end,
        'totals', case when r.status = 'confirmed' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'confirmed_at', r.confirmed_at, 'superseded', r.superseded_at is not null)
        -- how each goods line is tracked, frozen at confirmation
        || public.customer_order_line_tracking(o, r)
        -- what the customer calls each goods line, frozen at confirmation
        || public.customer_order_line_customer_code(o, r)
        order by r.revision)
      from public.customer_order_revisions r where r.order_id = o.id), '[]'::jsonb),
    'invoicing', (select jsonb_build_object('invoice_id', i.invoice_id, 'number', v.number, 'invoiced_at', i.invoiced_at)
      from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id where i.order_id = o.id),
    -- the payment of the order's invoice, read from it: none while there is no invoice
    'payment', public.customer_order_payment(o),
    -- the seller's ship day, moved without a revision, at the version a change names
    'ship_confirmed_on', (select s.ship_confirmed_on from public.customer_order_ship_dates s
                           where s.order_id = o.id and s.line_id = ''),
    'ship_dates_version', o.ship_dates_version,
    'late', public.customer_order_late(o),
    -- what is delivered and left, per line, and whether a part of it may leave
    'delivery', public.customer_order_delivery(o),
    'goods_to_deliver', o.order_type <> 'return' and o.status in ('confirmed', 'invoiced') and exists (
      select 1 from public.order_goods_left(o.id) g where g.quantity_left > 0))
    -- the lots and pieces that left, by line, read from the movements
    || case when public.feature_effective(o.workspace_id, 'goodsDelivery') is true and o.order_type <> 'return'
            then jsonb_build_object('delivered_tracking', public.goods_delivery_tracking(o.workspace_id, 'order', o.id))
            else '{}'::jsonb end;
$function$;

revoke execute on function public.customer_order_json(public.customer_orders) from public, anon, authenticated;

-- confirm_customer_order_v1: the codes become part of what is frozen
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.confirm_customer_order_v1(uuid, uuid, integer, integer)'::regprocedure),
    $o$    || case when public.feature_effective(p_workspace_id, 'goodsDelivery') is true and v_o.order_type <> 'return'$o$,
    $n$    || case when public.customer_item_codes_on(p_workspace_id)
            then jsonb_build_object('line_customer_code',
                                    public.document_lines_customer_code(p_workspace_id, v_o.subject_member_id, v_rev.lines))
            else '{}'::jsonb end
    || case when public.feature_effective(p_workspace_id, 'goodsDelivery') is true and v_o.order_type <> 'return'$n$);
  if v_def is null then
    raise exception '1399: the confirm_customer_order_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('customerItemCodes', 'billingCustomers', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.customerItemCodes', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.billingCustomers"],"process":"billingPayments"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the builtin template association_fr names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectSchedule":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- the addition orders lists customerItemCodes (dart run tool/build_setup_steps.dart)
-- restates 1395
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["autoCheckInOut","nfcSeatTags","capacityKpi"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","numberSequences","workspaceStatus","invoiceSettlement","invoiceJourney","invoicingWizard","invoiceEmail","standaloneInvoicing","billingCustomers","paymentTermProfiles","invoiceCreditNotes"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","scheduledExpenses","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"statements"}]},{"level":"full","features":["purchases","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","unitsOfMeasure"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary","dataTakeOn"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":3,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","for_places":true,"features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","for_places":true,"features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","for_places":true,"features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]},{"addition":"sessions","process":"money","needs":"statements","features":["sessions","sessionPasses","sessionNotices","sessionAppointments","sessionRequests"]},{"addition":"teachers","process":"money","needs":"statements","features":["sessionRoomReservations","sessionRoomHire","sessionFreelanceFees"]},{"addition":"member_invoices","process":"money","needs":"invoices","features":["usageRecords","expenseRepartitionWizard","memberPaymentTerms","usageReport","subscriptionInvoices","usageInvoices","expenseRepartition","settlementFold","useCatalogue"]},{"addition":"quotes","process":"money","needs":"invoices","features":["customerQuotes"]},{"addition":"orders","process":"money","needs":"invoices","features":["salesOrders","oneTimeCustomers","deliveryCharges","customerItemCodes"]},{"addition":"projects","process":"money","needs":"invoices","features":["serviceFulfilment","projectSchedule"]},{"addition":"till","process":"money","needs":"invoices","features":["counterReceipts","counterTillSessions","counterOfflineCash","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","counterStockOnKeys","tillCategories","counterTagSales","counterTseDe","counterIscaFr"]},{"addition":"premises","process":"purchases","needs":"full","features":["premisesLease","assetRegister"]},{"addition":"sites","process":"operations","needs":"basic","features":["multiSite"]},{"addition":"client_records","process":"community","needs":"basic","features":["clientRecords"]},{"addition":"staff","process":"community","needs":"basic","features":["memberAbsences","employees"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design","member_invoices"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock","member_invoices","sites","client_records","staff"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1399);
