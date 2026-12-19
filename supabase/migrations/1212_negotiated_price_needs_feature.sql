-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (negotiated_item_price restated with the same signature; member_statement patched at one anchor, its answer gains
-- negotiated.applied. An app of the last release reads the statement and files charges as before; while the workspace
-- has Price negotiations off it is shown, and charged, the catalogue price.)
--
-- #5248 -- a negotiated price applies only while the workspace has Price negotiations (priceNegotiations) on:
--   1. negotiated_item_price answers null unless feature_effective(<the member's workspace>, 'priceNegotiations'), so
--      its callers (record_service_charge, record_service_charge_v1, buy_package) take the catalogue price.
--   2. member_statement applies the deal's fee, overage rate and supplement discount only with the feature on. Its
--      negotiated block still says what was agreed ('active') and now says whether it is applied ('applied').
-- Stored deals stay as they are: nothing is superseded, cancelled or deleted, and turning the feature back on applies
-- them again within their own validity. Charges, packages and invoices already filed keep their amounts; an invoiced
-- month keeps its frozen terms.

-- ── 1. the deal's item price, only while the feature is on ────────────────────
create or replace function public.negotiated_item_price(p_member_id uuid, p_kind text, p_item_id uuid)
returns integer
language sql
stable
security definer
set search_path = public
as $fn$
  select (n.items -> p_kind ->> p_item_id::text)::int
    from public.price_negotiations n
    join public.members m on m.id = n.member_id
   where n.member_id = p_member_id and n.status = 'active' and n.valid_from <= current_date
     and public.is_member_of(m.workspace_id)
     -- #5248: a deal applies only while Price negotiations is on; off, it stays stored
     and public.feature_effective(m.workspace_id, 'priceNegotiations')
   limit 1;
$fn$;

-- ── 2. the statement: the deal's fee, overage and discount only while the feature is on ──
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then
    return replace(p_def, p_old, p_new);
  end if;
  if position(p_old in p_def) > 0 then
    return null;
  end if;
  -- the hosted body and the replay from empty may wrap lines differently: every whitespace run is whitespace
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'));
  return case when v_out = p_def then null else v_out end;
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

do $patch$
declare
  v_def text := pg_get_functiondef('public.member_statement(uuid, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$    if v_neg.id is not null then
      if v_neg.fee_cents is not null then v_base := v_neg.fee_cents; end if;
      if v_neg.overage_fee_cents is not null then v_overage_rate := v_neg.overage_fee_cents; end if;
    end if;
    v_negotiated := jsonb_build_object(
      'default_fee_cents', v_default_fee,
      'default_overage_fee_cents', v_default_overage,
      'fee_cents', v_neg.fee_cents,
      'overage_fee_cents', v_neg.overage_fee_cents,
      'discount_percent', v_neg.discount_percent,
      'valid_from', v_neg.valid_from,
      'active', v_neg.id is not null);
    v_discount := coalesce(v_neg.discount_percent, 0);$o$,
    $n$    -- #5248: the deal is applied only while Price negotiations is on; off, it is reported, not applied
    v_negotiated := jsonb_build_object(
      'default_fee_cents', v_default_fee,
      'default_overage_fee_cents', v_default_overage,
      'fee_cents', v_neg.fee_cents,
      'overage_fee_cents', v_neg.overage_fee_cents,
      'discount_percent', v_neg.discount_percent,
      'valid_from', v_neg.valid_from,
      'active', v_neg.id is not null,
      'applied', v_neg.id is not null and public.feature_effective(v_member.workspace_id, 'priceNegotiations'));
    if (v_negotiated ->> 'applied')::boolean then
      if v_neg.fee_cents is not null then v_base := v_neg.fee_cents; end if;
      if v_neg.overage_fee_cents is not null then v_overage_rate := v_neg.overage_fee_cents; end if;
      v_discount := coalesce(v_neg.discount_percent, 0);
    end if;$n$);
  if v_def is null then
    raise exception '#5248: the deal block of member_statement is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1212);
