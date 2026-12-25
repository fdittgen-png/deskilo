-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a line with the reason opening may bring its goods as a new lot, with what they cost or with the word that nobody
--  knows it. Both were refused before; an app that does not send them books what it always booked.)
--
-- The goods on the shelves on the first day come with their cost.
--
--   * stock_move_v1 with the reason opening takes new_lot, as a receipt does: with total_cost_minor the goods are worth
--     that from the first day.
--   * A new_lot of an opening may say cost_state "unknown" and nothing else about its cost: the goods count, and their
--     value is said to be unknown, as after a put-away without a price. Never 0, as if they had cost nothing.
--   * Everything else stays refused: a new_lot with neither, "known" beside no cost, "unknown" beside a cost, and the
--     three words of a put-away on a line with any other reason.
--   * stock_never_moved_v1 (new) answers what can be entered that way: the items kept in stock that never moved, and of
--     an item kept by variant each variant that never moved.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.stock_apply_lines(uuid, uuid, uuid, jsonb, text, timestamptz, jsonb, text)'::regprocedure),
    $o$(e -> 'new_lot') ?| array['cost_state', 'cost_source', 'quantity_received'])) then$o$,
    $n$(e -> 'new_lot') ?| array['cost_state', 'cost_source', 'quantity_received']
                -- goods already on the shelves may cost what nobody knows any more: that word, and nothing beside it
                and not coalesce(p_reason = 'opening' and e -> 'new_lot' ->> 'cost_state' = 'unknown'
                                 and not (e -> 'new_lot') ?| array['cost_source', 'quantity_received', 'total_cost_minor',
                                                                   'source_currency', 'source_rate'], false))) then$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$      if p_mode not in ('generic', 'put_away') or p_reason <> 'receipt' or v_lot is not null or not v_fv$o$,
    $n$      if p_mode not in ('generic', 'put_away') or p_reason not in ('receipt', 'opening') or v_lot is not null or not v_fv$n$);
  if v_def is null then raise exception '1379: stock_apply_lines anchors are not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

create or replace function public.stock_never_moved_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $fn$
begin
  perform public.stock_reader(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('item_id', s.id, 'variant_id', v.id,
             'variant_label', case when v.id is not null then public.stock_variant_label(v.id) end) order by s.name, s.id, v.canonical)
      from public.services s
      left join public.item_variants v on v.workspace_id = s.workspace_id and v.item_id = s.id and v.active
     where s.workspace_id = p_workspace_id and s.stockable and s.active
       -- goods that moved without naming a variant may have been any of them
       and not exists (select 1 from public.stock_movements m
                        where m.workspace_id = s.workspace_id and m.item_id = s.id
                          and (v.id is null or m.variant_id is null or m.variant_id = v.id))), '[]'::jsonb);
end
$fn$;
revoke execute on function public.stock_never_moved_v1(uuid) from public, anon;
grant execute on function public.stock_never_moved_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1379);
