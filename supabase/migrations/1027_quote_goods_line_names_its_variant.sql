-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (customer_quote_line_clean patched at one asserted anchor of its live definition; nothing stored changes)
--
-- #4544 -- a quote cannot hold a goods line that its invoice would refuse: a goods item that has active variants needs one named on
-- the line (the same rule standalone_invoice_goods_input applies to an invoice, `line_N_variant`), and a named variant must be an
-- active variant of that item. The line is reported missing the way every other field of a quote line is, so the quote's save
-- answers it in words; a quote converted to an invoice keeps the variant (the lines are copied whole).

create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text language plpgsql as $fn$
begin
  if p_def is null or length(p_def) - length(replace(p_def, p_old, '')) <> length(p_old) then
    raise exception '1027: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end;
$fn$;

do $quote$
declare
  v_def text := pg_get_functiondef('public.customer_quote_line_clean(jsonb, integer)'::regprocedure);
begin
  v_def := pg_temp.anchor_once(v_def,
    $a$(p_line ->> 'variant_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    v_missing := v_missing || (v_pre || 'variant');
  end if;$a$,
    $a$(p_line ->> 'variant_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    v_missing := v_missing || (v_pre || 'variant');
  end if;
  -- #4544: a goods item with active variants names one, and it is one of that item's
  if v_supply = 'goods' and coalesce(p_line ->> 'item_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
     and not ((v_pre || 'variant') = any (v_missing)) then
    if nullif(p_line ->> 'variant_id', '') is null then
      if exists (select 1 from public.item_variants x where x.item_id = (p_line ->> 'item_id')::uuid and x.active) then
        v_missing := v_missing || (v_pre || 'variant');
      end if;
    elsif not exists (select 1 from public.item_variants x
                       where x.id = (p_line ->> 'variant_id')::uuid and x.item_id = (p_line ->> 'item_id')::uuid and x.active) then
      v_missing := v_missing || (v_pre || 'variant');
    end if;
  end if;$a$,
    'the variant check');
  execute v_def;
end
$quote$;

select public.set_deskilo_schema_version(1027);
