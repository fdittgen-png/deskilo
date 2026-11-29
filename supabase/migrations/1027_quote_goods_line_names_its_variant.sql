-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (catalogue_service_lines_missing patched at one asserted anchor of its live definition; nothing stored changes)
--
-- #4544 -- a quote cannot hold a goods line that its invoice would refuse. The check that already reads the business's catalogue when a
-- quote draft is saved (catalogue_service_lines_missing, scoped to the quote's business) also reads its goods: a goods item of the
-- business that has active variants needs one named on the line (the rule standalone_invoice_goods_input applies to an invoice,
-- `line_N_variant`), and a named variant must be an active variant of that item. An item that is not the business's is not read at
-- all, so the check says nothing about another business's stock. The quote's save answers it in words like every other missing field;
-- a quote converted to an invoice keeps the variant (its lines are copied whole).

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
  v_def text := pg_get_functiondef('public.catalogue_service_lines_missing(uuid, jsonb, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_once(v_def,
    $a$    if jsonb_typeof(e) <> 'object' or nullif(e ->> 'service_id', '') is null then continue; end if;$a$,
    $a$    -- #4544: a goods line of an item of this business that has active variants names one of them
    if jsonb_typeof(e) = 'object' and coalesce(e ->> 'supply', '') = 'goods'
       and coalesce(e ->> 'item_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       and exists (select 1 from public.services s where s.id = (e ->> 'item_id')::uuid and s.workspace_id = p_workspace_id)
       and not ('line_' || v_idx || '_variant' = any (v_out)) then
      if nullif(e ->> 'variant_id', '') is null then
        if exists (select 1 from public.item_variants x
                    where x.item_id = (e ->> 'item_id')::uuid and x.workspace_id = p_workspace_id and x.active) then
          v_out := v_out || ('line_' || v_idx || '_variant');
        end if;
      elsif (e ->> 'variant_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
            and not exists (select 1 from public.item_variants x
                             where x.id = (e ->> 'variant_id')::uuid and x.item_id = (e ->> 'item_id')::uuid
                               and x.workspace_id = p_workspace_id and x.active) then
        v_out := v_out || ('line_' || v_idx || '_variant');
      end if;
    end if;
    if jsonb_typeof(e) <> 'object' or nullif(e ->> 'service_id', '') is null then continue; end if;$a$,
    'the line loop');
  execute v_def;
end
$quote$;

select public.set_deskilo_schema_version(1027);
