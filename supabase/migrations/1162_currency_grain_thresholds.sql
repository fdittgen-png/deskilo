-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three purchase functions and the project's bill patched at one anchor each: amounts follow the workspace currency's grain)
--
-- #4938 point 12 -- a purchase threshold is set in whole units of the workspace's currency
-- (purchase.single_approval_below_units, purchase.payment_checker_from_units) and was compared with minor units
-- as if every currency had two decimals (`* 100`): a yen threshold of 50 000 meant 5 000 000 yen, a dinar's 500 meant
-- 50 dinars. Each now scales by the currency's own grain (currency_minor_digits: 0, 2 or 3); for a two-decimal
-- currency nothing changes. Patched in the live definitions (CREATE OR REPLACE keeps their grants).

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) = 0 then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare
  v_grain constant text :=
    'power(10, public.currency_minor_digits((select w.currency_code from public.workspaces w where w.id = p_workspace_id)))::bigint';
  v_def text;
  v_new text;
begin
  v_def := pg_get_functiondef('public.decide_purchase_v1(uuid, uuid, int, boolean, text, uuid)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$'purchase.single_approval_below_units') #>> '{}')::bigint, 0) * 100) then$o$,
    $n$'purchase.single_approval_below_units') #>> '{}')::bigint, 0) * $n$ || v_grain || ') then');
  if v_new is null then
    raise exception 'decide_purchase_v1: anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;

  v_def := pg_get_functiondef('public.purchase_approval_eligible(uuid, uuid)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$'purchase.single_approval_below_units') #>> '{}')::bigint, 0) * 100$o$,
    $n$'purchase.single_approval_below_units') #>> '{}')::bigint, 0) * $n$ || v_grain);
  if v_new is null then
    raise exception 'purchase_approval_eligible: anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;

  v_def := pg_get_functiondef('public.record_supplier_payment_v1(uuid, uuid, bigint, int, uuid, date, text, text)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$'purchase.payment_checker_from_units') #>> '{}')::bigint * 100$o$,
    $n$'purchase.payment_checker_from_units') #>> '{}')::bigint * $n$ || v_grain);
  if v_new is null then
    raise exception 'record_supplier_payment_v1: anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;

  -- #4938 -- the project's purchase line (1155, #5004): a cost in the workspace's currency becomes minor units at that
  -- currency's grain, not at two decimals
  v_def := pg_get_functiondef('public.project_work_v1(uuid, text, jsonb)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$'gross_cents',round(e.cost*100*qty)$o$,
    $n$'gross_cents',round(e.cost*power(10, public.currency_minor_digits((select x.currency_code from public.workspaces x where x.id = w)))*qty)$n$);
  if v_new is null then
    raise exception 'project_work_v1: anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

select public.set_deskilo_schema_version(1162);
