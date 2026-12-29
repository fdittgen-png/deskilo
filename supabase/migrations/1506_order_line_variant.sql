-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one empty column, new fields on a line of a purchase order and of the terms two businesses share; an app of the last release
-- does not send the field: its order keeps the variants it has, and its receipt goes on naming one itself)
--
-- A line of a purchase order names the variant that is ordered, and two linked businesses keep it from the order to the shelf.
--
--   * purchase_order_lines.variant_id: empty for the lines of before. The key holds business, item and variant together.
--   * save_purchase_order_core reads it; a line without the key keeps what was stored (purchase_lines_keep_variants).
--   * The terms of an order carry the code of the variant, or the code of the item marked as such (code_of_item), and the
--     variant in words. A code of the item never names a variant at the seller, whatever it stands for there: a person chooses.
--   * The seller's draft has the variant its own code names; without one the words stand in the text of the line.
--   * What the seller says names the variant in words too. When it picks another variant the buyer is asked, with a code or without.
--     The buyer's line then has its variant of that code or name; without one the variant is open and the text says it.
--   * A variant the buyer asks for that no code of the seller names is left open in the seller's draft, which then chooses.
--   * The put-away takes the variant of the line where none is named. What arrived instead is kept with the receipt.
--
-- Refusals: DKG11 variant_unknown at lines[N].variant_id, in the words the put-away has for it.

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

alter table public.item_variants add constraint item_variants_workspace_item_id_key unique (workspace_id, item_id, id);
-- audience: all row readers (whoever reads the purchase order reads which variant is ordered)
alter table public.purchase_order_lines add column variant_id uuid;
alter table public.purchase_order_lines add constraint purchase_order_lines_variant_fkey
  foreign key (workspace_id, service_id, variant_id) references public.item_variants (workspace_id, item_id, id) on delete set null (variant_id);
create index purchase_order_lines_variant on public.purchase_order_lines (variant_id) where variant_id is not null;

-- The lines an app sends, each with a variant_id. A line that has the key says it itself. One without it is of an app that does
-- not know variants: it gets the variant stored for its item. With several lines of one item it is the line that says the same,
-- else the one at the same place; when lines were taken out or moved and nothing tells them apart, none.
create function public.purchase_lines_keep_variants(p_was jsonb, p_lines jsonb)
 returns jsonb
 language sql
 immutable
 set search_path to ''
as $function$
  with was as (
    select e ->> 'service_id' as item, e ->> 'variant_id' as variant, row_number() over (partition by e ->> 'service_id' order by i) as place,
           jsonb_build_array(btrim(e ->> 'description'), trim_scale((e ->> 'quantity')::numeric), coalesce(e ->> 'unit', ''), (e ->> 'unit_price_cents')::numeric) as said
      from jsonb_array_elements(p_was) with ordinality x(e, i) where e ->> 'service_id' is not null
  ), item as (
    select w.item, count(*) as many, count(distinct coalesce(w.variant, '')) as kinds, min(w.variant) as variant from was w group by w.item
  ), line as (
    select e, i, lower(e ->> 'service_id') as item, not e ? 'variant_id' as asks,
           row_number() over (partition by lower(e ->> 'service_id') order by i) as place, count(*) over (partition by lower(e ->> 'service_id')) as many,
           case when p_was <> '[]' then jsonb_build_array(btrim(e ->> 'description'), trim_scale(nullif(e ->> 'quantity', '')::numeric), btrim(coalesce(e ->> 'unit', '')),
             nullif(e ->> 'unit_price_cents', '')::numeric) end as said
      from jsonb_array_elements(p_lines) with ordinality x(e, i)
  ), seen as (
    select l.*, exists (select 1 from was w where w.item = l.item and w.said = l.said)
            and not exists (select 1 from was w where w.item = l.item and w.place = l.place and w.said = l.said) as moved from line l
  )
  select jsonb_agg(case when not s.asks or k.item is null then s.e else s.e || jsonb_build_object('variant_id', case
      when k.kinds = 1 then case when s.place <= k.many then k.variant end
      when (select count(distinct coalesce(w.variant, '')) from was w where w.item = s.item and w.said = s.said) = 1
        then (select min(w.variant) from was w where w.item = s.item and w.said = s.said)
      when s.many = k.many and not exists (select 1 from seen o where o.item = s.item and o.moved)
        then (select w.variant from was w where w.item = s.item and w.place = s.place) end) end order by s.i)
    from seen s left join item k on k.item = s.item;
$function$;
revoke execute on function public.purchase_lines_keep_variants(jsonb, jsonb) from public, anon, authenticated;

-- The supplier's code for an ordered item and variant. The variant's own code is the only active one, else the preferred. Without
-- one it is the code of the item, and of_item says that it does not name the variant. The code of another variant is never sent.
create function public.interworkspace_purchase_variant_code(p_workspace_id uuid, p_supplier uuid, p_item uuid, p_variant uuid)
 returns table(code text, several boolean, of_item boolean)
 language sql
 stable security definer
 set search_path to ''
as $function$
  select c.code, c.several, false from public.interworkspace_purchase_code(p_workspace_id, p_supplier, p_item) c where p_variant is null
  union all
  select f.code, f.codes > 0 and f.code is null, f.code is not null and f.own = 0
    from (select max(g.own) as own, count(*) as codes,
                 case when count(*) = 1 then min(g.article_ref)
                      when count(*) filter (where g.preferred) = 1 then min(g.article_ref) filter (where g.preferred) end as code
            from (select m.article_ref, m.preferred, m.variant_id, count(m.variant_id) over () as own from public.supplier_item_mappings m
                   where m.workspace_id = p_workspace_id and m.supplier_id = p_supplier and m.item_id = p_item and m.active
                     and (m.variant_id is null or m.variant_id = p_variant)) g
           where (g.variant_id is not null) = (g.own > 0)) f
   where p_variant is not null;
$function$;
revoke execute on function public.interworkspace_purchase_variant_code(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- A line of the terms with its variant in the words of its text, once.
create function public.interworkspace_variant_text(p_line jsonb)
 returns jsonb
 language sql
 immutable
 set search_path to ''
as $function$
  select case when coalesce(p_line ->> 'variant', '') = '' or position(p_line ->> 'variant' in coalesce(p_line ->> 'description', '')) > 0 then p_line
    else p_line || jsonb_build_object('description', concat_ws(' · ', nullif(btrim(p_line ->> 'description'), ''), p_line ->> 'variant')) end;
$function$;
revoke execute on function public.interworkspace_variant_text(jsonb) from public, anon, authenticated;

-- Whether two lines say the same, with the variant in the text or beside it.
-- restates 1437
CREATE OR REPLACE FUNCTION public.interworkspace_same_text(p_a jsonb, p_b jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(bool_or(case when a.l #>> '{unit,code}' is not distinct from b.l #>> '{unit,code}' then left(btrim(a.l ->> 'description'), 300) = left(btrim(b.l ->> 'description'), 300)
    when b.l -> 'unit' is null then left(public.interworkspace_line_text(a.l, false), 300) = left(btrim(b.l ->> 'description'), 300)
    when a.l -> 'unit' is null then left(public.interworkspace_line_text(b.l, false), 300) = left(btrim(a.l ->> 'description'), 300) end), false)
    from (values (p_a), (public.interworkspace_variant_text(p_a))) a(l) cross join (values (p_b), (public.interworkspace_variant_text(p_b))) b(l);
$function$;
revoke execute on function public.interworkspace_same_text(jsonb, jsonb) from public, anon, authenticated;

-- Whether the seller's and the buyer's line mean the same. Two codes decide as before. Where one is missing the variant decides:
-- the buyer's is the seller's by name, or the text of the seller's line names it. A buyer who left it open is asked nothing.
-- restates 1437
CREATE OR REPLACE FUNCTION public.interworkspace_same_thing(p_order public.interworkspace_orders, p_sale jsonb, p_purchase jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.interworkspace_same_text(p_sale, p_purchase) and case
    when p_sale ->> 'article_code' is not null and p_purchase ->> 'article_code' is not null then
      p_sale ->> 'article_code' = p_purchase ->> 'article_code'
      or exists (select 1 from public.billing_party_links b
          cross join lateral public.interworkspace_seller_item(p_order.workspace_id, b.member_id, p_purchase ->> 'article_code') f
          where b.id = p_order.billing_link_id
            and public.interworkspace_seller_code(p_order.workspace_id, f.item_id, f.variant_id) = p_sale ->> 'article_code')
    when coalesce(p_purchase ->> 'variant', '') = '' then true
    when coalesce(p_sale ->> 'variant', '') <> '' then p_sale ->> 'variant' = p_purchase ->> 'variant'
    else position(p_purchase ->> 'variant' in coalesce(p_sale ->> 'description', '')) > 0 end;
$function$;
revoke execute on function public.interworkspace_same_thing(public.interworkspace_orders, jsonb, jsonb) from public, anon, authenticated;

-- The variant of the buyer's item that is called as the variant of the seller's line is; null when none or more than one is.
create function public.interworkspace_variant_named(p_item uuid, p_name text)
 returns uuid
 language sql
 stable security definer
 set search_path to ''
as $function$
  select case when count(*) = 1 then (array_agg(x.id))[1] end from public.item_variants x
   where x.item_id = p_item and x.active and public.stock_variant_label(x.id) = p_name;
$function$;
revoke execute on function public.interworkspace_variant_named(uuid, text) from public, anon, authenticated;

-- A line of the seller's draft from a line of the terms: the variant its code names, else the variant in words.
-- restates 1437
CREATE OR REPLACE FUNCTION public.interworkspace_sales_line(p_workspace_id uuid, p_customer uuid, p_line jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_strip_nulls(jsonb_build_object('line_id', p_line -> 'id',
      'description', left(public.interworkspace_line_text(case when f.variant_id is null or p_line ? 'code_of_item' or not s.stockable then public.interworkspace_variant_text(p_line) else p_line end, k.known), 300),
      'quantity', p_line -> 'quantity', 'unit', case when k.known then p_line -> 'unit' end,
      'unit_price', trim_scale((p_line ->> 'unit_price_cents')::numeric / 100)::text, 'basis', 'net', 'base_quantity', '1',
      'supply', case when s.stockable then 'goods' else coalesce(s.supply_class, 'general') end,
      'item_id', case when s.stockable then s.id end, 'variant_id', case when s.stockable and not p_line ? 'code_of_item' then f.variant_id end,
      'service_id', case when not s.stockable then s.id end,
      'vat_rate_id', (select r.id from public.vat_rates r where r.id = s.vat_rate_id and r.active), 'price_source', 'manual'))
    from (select 1) one
    left join lateral public.interworkspace_seller_item(p_workspace_id, p_customer, p_line ->> 'article_code') f on true
    left join public.services s on s.id = f.item_id
   cross join lateral (select public.unit_is_pickable(p_workspace_id, p_line #>> '{unit,code}', f.item_id) as known) k;
$function$;
revoke execute on function public.interworkspace_sales_line(uuid, uuid, jsonb) from public, anon, authenticated;

do $do$
declare
  v_def text := pg_get_functiondef('public.save_purchase_order_core(uuid,uuid,uuid,integer,jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$  v_closed date;
begin$a$,
    $b$  v_closed date;
  v_was jsonb := '[]';
  v_variant uuid;
begin$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$    delete from public.purchase_order_lines where order_id = v_order.id;$a$,
    $b$    select coalesce(jsonb_agg(to_jsonb(l) order by l.line_no), '[]') into v_was from public.purchase_order_lines l where l.order_id = v_order.id;
    delete from public.purchase_order_lines where order_id = v_order.id;$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$  for e in select value from jsonb_array_elements(p_payload -> 'lines') loop$a$,
    $b$  -- an app of before does not send the key: its lines keep the variant they had
  for e in select value from jsonb_array_elements(public.purchase_lines_keep_variants(v_was, p_payload -> 'lines')) loop$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$    v_desc := btrim(coalesce(e ->> 'description', ''));$a$,
    $b$    if not pg_input_is_valid(coalesce(e ->> 'variant_id', ''), 'uuid') and nullif(e ->> 'variant_id', '') is not null then
      perform public.stock_config_refuse(format('lines[%s].variant_id', n - 1), 'variant_unknown');
    end if;
    v_variant := nullif(e ->> 'variant_id', '')::uuid;
    -- a variant out of use is not ordered anew; the line that has it keeps it
    if v_variant is not null and not exists (
         select 1 from public.item_variants x where x.id = v_variant and x.item_id = v_item and x.workspace_id = p_workspace_id
            and (x.active or exists (select 1 from jsonb_array_elements(v_was) w where w ->> 'variant_id' = x.id::text))) then
      perform public.stock_config_refuse(format('lines[%s].variant_id', n - 1), 'variant_unknown');
    end if;
    v_desc := btrim(coalesce(e ->> 'description', ''));$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$unit_price_cents, vat_rate_percent, vat_rate_id)
    values$a$,
    $b$unit_price_cents, vat_rate_percent, vat_rate_id, variant_id)
    values$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$v_price, v_rate, v_rate_id);$a$,
    $b$v_price, v_rate, v_rate_id, v_variant);$b$);
  if v_def is null then raise exception 'save_purchase_order_core is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.purchase_order_json(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$'service_id', l.service_id, 'description'$a$,
    $b$'service_id', l.service_id, 'variant_id', l.variant_id, 'variant', public.stock_variant_label(l.variant_id), 'description'$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$'several_codes', public.purchase_line_says_no_code(o, l.service_id)$a$,
    $b$-- the name of the variant goes with the order: nothing is left to say in the text
               'several_codes', l.variant_id is null and public.purchase_line_says_no_code(o, l.service_id)$b$);
  if v_def is null then raise exception 'purchase_order_json is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.purchase_order_lines_guard()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$(new.order_id, new.line_no, new.service_id,$a$,
    $b$(new.order_id, new.line_no, new.service_id, new.variant_id,$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$(old.order_id, old.line_no, old.service_id,$a$,
    $b$(old.order_id, old.line_no, old.service_id, old.variant_id,$b$);
  if v_def is null then raise exception 'purchase_order_lines_guard is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.interworkspace_line_moves(text,public.purchase_order_lines,public.purchase_order_lines)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$(p_new.service_id, p_new.description, p_new.unit) is distinct from (p_old.service_id, p_old.description, p_old.unit)$a$,
    $b$(p_new.service_id, p_new.variant_id, p_new.description, p_new.unit) is distinct from (p_old.service_id, p_old.variant_id, p_old.description, p_old.unit)$b$);
  if v_def is null then raise exception 'interworkspace_line_moves is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.interworkspace_purchase_terms(public.purchase_orders)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$'several_codes', case when c.several then true end)$a$,
    $b$'several_codes', case when c.several then true end,
        'variant', public.stock_variant_label(l.variant_id), 'code_of_item', case when c.of_item then true end)$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$public.interworkspace_purchase_code(l.workspace_id, p_order.supplier_id, l.service_id) c$a$,
    $b$public.interworkspace_purchase_variant_code(l.workspace_id, p_order.supplier_id, l.service_id, l.variant_id) c$b$);
  if v_def is null then raise exception 'interworkspace_purchase_terms is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.interworkspace_into_purchase_order(public.interworkspace_orders,uuid,jsonb,uuid,uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$        select f.item_id, u.known,$a$,
    $b$        select f.item_id, y.id as variant_id, u.known,$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$          left join public.services s on s.id = f.item_id
$a$,
    $b$          left join public.item_variants y on y.id = f.variant_id and y.item_id = f.item_id and y.active
          left join public.services s on s.id = f.item_id
$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$unit_price_cents, vat_rate_percent, vat_rate_id)
          values$a$,
    $b$unit_price_cents, vat_rate_percent, vat_rate_id, variant_id)
          values$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$k.percent, k.rate_id)
$a$,
    $b$k.percent, k.rate_id, k.variant_id)
$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$left(public.interworkspace_line_text(x.sale, u.known), 500) as said$a$,
    $b$-- a variant that is none of the buyer's stands in the text, for a person to choose
               left(public.interworkspace_line_text(case when y.id is null then public.interworkspace_variant_text(x.sale) else x.sale end, u.known), 500) as said$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$        if x.purchase is null then
          insert$a$,
    $b$        -- no code tells the item and only the variant is another one: the item stays, with its variant of that name; without
        -- one the variant is open, the text says what the seller wrote and the receipt asks
        if k.item_id is null and x.purchase is not null and (public.interworkspace_same_text(x.sale, x.purchase) or public.interworkspace_same_text(
             x.sale || jsonb_build_object('description', replace(x.sale ->> 'description', ' · ' || (x.sale ->> 'variant'), '')), x.purchase)) then
          v_line := (x.purchase ->> 'id')::uuid;
          update public.purchase_order_lines l set variant_id = n.variant, description = case when n.variant is null then k.said
                else left(public.interworkspace_line_text(x.sale, l.unit <> ''), 500) end,
              quantity = (x.sale ->> 'quantity')::numeric, unit_price_cents = (x.sale ->> 'unit_price_cents')::bigint
            from (select public.interworkspace_variant_named(w.service_id, x.sale ->> 'variant') as variant from public.purchase_order_lines w where w.id = v_line) n
           where l.id = v_line;
        elsif x.purchase is null then
          insert$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$set service_id = k.item_id, description$a$,
    $b$set service_id = k.item_id, variant_id = k.variant_id, description$b$);
  if v_def is null then raise exception 'interworkspace_into_purchase_order is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.interworkspace_make_purchase_order_core(uuid,uuid,uuid,jsonb,jsonb,uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$jsonb_build_object('service_id', f.item_id,$a$,
    $b$jsonb_build_object('service_id', f.item_id,
        'variant_id', (select x.id from public.item_variants x where x.id = f.variant_id and x.item_id = f.item_id and x.active),$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$public.interworkspace_line_text(l.e, k.known)$a$,
    $b$public.interworkspace_line_text(case when exists (select 1 from public.item_variants x
            where x.id = f.variant_id and x.item_id = f.item_id and x.active) then l.e else public.interworkspace_variant_text(l.e) end, k.known)$b$);
  if v_def is null then raise exception 'interworkspace_make_purchase_order_core is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

-- what the seller says of a line names its variant in words, so whoever is asked about a change reads which one
do $do$
declare
  v_def text := pg_get_functiondef('public.interworkspace_sales_terms(uuid,text,jsonb,jsonb,date,date,date)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$      'article_code', public.interworkspace_seller_code($a$,
    $b$      'variant', public.stock_variant_label((v_in ->> 'variant_id')::uuid),
      'article_code', public.interworkspace_seller_code($b$);
  if v_def is null then raise exception 'interworkspace_sales_terms is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

-- a line of the buyer that names another variant of the item than the seller's line has: the draft takes the one its code names,
-- and where none does it has no variant and says it in words, so the seller chooses before it confirms. Its
-- price is the one the buyer names, else the seller says it, as for a new line.
do $do$
declare
  v_def text := pg_get_functiondef('public.interworkspace_into_sales_draft(public.interworkspace_orders,uuid,jsonb,uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$      when public.interworkspace_same_text(x.sale, w.e) and ($a$,
    $b$      when not another.variant and public.interworkspace_same_text(x.sale, w.e) and ($b$);
  v_def := pg_temp.anchor_replace(v_def, $a$'service_id', 'vat_rate_id')) end order by w.i)$a$,
    $b$'service_id', 'vat_rate_id') and not (another.variant and o.key = 'variant_id')) end order by w.i)$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$own(e) on own.e ->> 'line_id' = x.sale ->> 'id';$a$,
    $b$own(e) on own.e ->> 'line_id' = x.sale ->> 'id'
    left join lateral (select f.item_id, f.variant_id from public.interworkspace_seller_item(v_sale.workspace_id, v_sale.subject_member_id, w.e ->> 'article_code') f
         where f.variant_id is not null and not w.e ? 'code_of_item') named on true
    -- a variant no code names is the one of the line when the line calls it so, in its name or its text; else a person chooses
   cross join lateral (select case when named.variant_id is not null
        then named.item_id::text = own.e ->> 'item_id' and named.variant_id::text is distinct from own.e ->> 'variant_id'
        else own.e ->> 'variant_id' is not null and coalesce(w.e ->> 'variant', '') <> ''
          and w.e ->> 'variant' is distinct from public.stock_variant_label((own.e ->> 'variant_id')::uuid)
          and position(w.e ->> 'variant' in own.e ->> 'description') = 0 end is true as variant) another;$b$);
  if v_def is null then raise exception 'interworkspace_into_sales_draft is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

-- a new line in a change the buyer asks for says which of its variants the code stands for
do $do$
declare
  v_def text := pg_get_functiondef('public.change_counterpart_v1(uuid,uuid,integer,jsonb,date,uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$        'unit', case when v_unit is not null then jsonb_build_object('code', v_unit,$a$,
    $b$        'variant', (select public.stock_variant_label(f.variant_id) from public.interworkspace_buyer_item(p_workspace_id, v_purchase.supplier_id, e ->> 'article_code') f),
        'unit', case when v_unit is not null then jsonb_build_object('code', v_unit,$b$);
  if v_def is null then raise exception 'change_counterpart_v1 is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef((select p.oid from pg_catalog.pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'add_counterpart_item_v1'));
begin
  v_def := pg_temp.anchor_replace(v_def, $a$set service_id = v_item where id = v_line_id;$a$,
    $b$set service_id = v_item, variant_id = (select x.id
          from public.interworkspace_line_item(p_workspace_id, v_supplier, v_row.items, v_line) f
          join public.item_variants x on x.id = f.variant_id and x.item_id = v_item and x.active) where id = v_line_id;$b$);
  if v_def is null then raise exception 'add_counterpart_item_v1 is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.interworkspace_shipment(public.interworkspace_orders)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$select l.id, l.line_no, l.seller_ships_on,$a$,
    $b$select l.id, l.line_no, l.variant_id, l.seller_ships_on,$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$trim_scale(least(p.on_the_way, p.open))::text) order by$a$,
    $b$trim_scale(least(p.on_the_way, p.open))::text)
            || jsonb_strip_nulls(jsonb_build_object('variant', coalesce(public.stock_variant_label(p.variant_id),
              -- the buyer left it open: the one the seller's order in force has
              (select public.stock_variant_label((e ->> 'variant_id')::uuid) from public.customer_order_revisions r cross join jsonb_array_elements(r.lines) e
                where r.order_id = p_order.sales_order_id and r.status = 'confirmed' and r.superseded_at is null
                  and p.id::text in (e ->> 'line_id', p_order.line_matches ->> (e ->> 'line_id')) limit 1)))) order by$b$);
  if v_def is null then raise exception 'interworkspace_shipment is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.stock_put_away_apply(uuid,uuid,uuid,uuid,jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$    v_var := nullif(e ->> 'variant_id', '')::uuid;$a$,
    $b$    -- none named: the one that was ordered; another one that arrived stays with the allocation, the order is not rewritten
    v_var := coalesce(nullif(e ->> 'variant_id', '')::uuid, (select x.id from public.item_variants x
      where x.id = v_ol.variant_id and x.item_id = v_item.id and x.active));$b$);
  if v_def is null then raise exception 'stock_put_away_apply is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef((select p.oid from pg_catalog.pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'create_replenishment_draft_v1'));
begin
  v_def := pg_temp.anchor_replace(v_def, $a$      'service_id', v_item,
$a$,
    $b$      'service_id', v_item,
      'variant_id', (select x.id from public.item_variants x where x.id = coalesce(v_variant, v_m.variant_id) and x.item_id = v_item and x.active),
$b$);
  if v_def is null then raise exception 'create_replenishment_draft_v1 is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.remote_order_terms(public.purchase_orders)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$jsonb_agg(e || jsonb_strip_nulls($a$,
    $b$jsonb_agg(public.interworkspace_variant_text(e) || jsonb_strip_nulls($b$);
  v_def := pg_temp.anchor_replace(v_def, $a$public.interworkspace_seller_code(l.workspace_id, l.service_id, null)$a$,
    $b$public.interworkspace_seller_code(l.workspace_id, l.service_id, l.variant_id)$b$);
  if v_def is null then raise exception 'remote_order_terms is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

do $do$
declare
  v_def text := pg_get_functiondef('public.remote_order_line_found(uuid,uuid,jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$'item_id', f.item_id, 'variant_id', f.variant_id,$a$,
    $b$'item_id', f.item_id, 'variant_id', case when not p_line ? 'code_of_item' then f.variant_id end,$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$when f.variant_id is null and public.item_has_variants$a$,
    $b$when (f.variant_id is null or p_line ? 'code_of_item') and public.item_has_variants$b$);
  if v_def is null then raise exception 'remote_order_line_found is not as expected' using errcode = 'DKQ05'; end if;
  execute v_def;
end $do$;

-- What the variant of a line is called, for whoever may read the line: the list of the orders asks for it beside the columns.
create function public.purchase_line_variant(p_line public.purchase_order_lines)
 returns text
 language sql
 stable security definer
 set search_path to ''
as $function$
  select public.stock_variant_label(l.variant_id) from public.purchase_order_lines l
   where l.id = p_line.id and l.variant_id is not null and not public.mcp_is_delegated()
     and l.workspace_id in (select public.workspaces_permitting(array['managePurchases', 'viewFinances']));
$function$;
revoke execute on function public.purchase_line_variant(public.purchase_order_lines) from public, anon;
grant execute on function public.purchase_line_variant(public.purchase_order_lines) to authenticated;

select public.set_deskilo_schema_version(1506);
