-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function, workspace_vat_tax_point, executable by the service role only; create_invoice patched at six
--  anchors, its parameters unchanged; vat_tax_point(period) untouched for its other callers. An app of the last
--  release calls none of the new function; create_invoice answers it as before, with the tax point taken on the
--  workspace's day.)
--
-- #5296 -- the period tax point of an invoice reads the workspace's day, not the database's.
--
-- vat_tax_point(period) is the least of the period's last day and the database's day (UTC). Near midnight a workspace
-- east or west of UTC took the tax point of the wrong day for a period that ends after its own today: a workspace at
-- UTC+13 already on its next day got the day before, one at UTC-10 still on its day got the day after. The standalone
-- path already caps its tax point at workspace_today. workspace_vat_tax_point(workspace, period) does the same for a
-- period: the least of the period's last day and the workspace's day. create_invoice reads it wherever it read the
-- period's tax point (the 0 % category, each line's category, the sales tax statement, the components and the
-- exemption reason), so every one of them takes the same day. The one-argument form keeps its meaning for
-- invoice_lines_for, member_statement and the VAT return readers.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── the workspace's tax point of a period ──────────────────────────────────
-- The period's last day, or the workspace's day when the period has not ended there yet.
create or replace function public.workspace_vat_tax_point(p_workspace_id uuid, p_period text)
returns date
language sql stable set search_path = public as $fn$
  select least(
    (to_date(p_period || '-01', 'YYYY-MM-DD') + make_interval(months => 1))::date - 1,
    public.workspace_today(p_workspace_id));
$fn$;
revoke execute on function public.workspace_vat_tax_point(uuid, text) from public, anon, authenticated;

-- ── create_invoice: every reading of the period's tax point takes the workspace's day ──
do $patch$
declare
  v_def text := pg_get_functiondef(
    'public.create_invoice(uuid, uuid, text, uuid, boolean, text, boolean, text, text, text)'::regprocedure);
begin
  -- 1. the seller's own 0 % category
  v_def := pg_temp.anchor_replace(v_def,
    $o$'not_subject'),
    public.vat_tax_point(p_period));$o$,
    $n$'not_subject'),
    public.workspace_vat_tax_point(p_workspace_id, p_period));$n$);
  if v_def is null then raise exception 'create_invoice: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  -- 2. each line's category
  v_def := pg_temp.anchor_replace(v_def,
    $o$p_workspace_id, public.vat_tax_point(p_period), v_treatment$o$,
    $n$p_workspace_id, public.workspace_vat_tax_point(p_workspace_id, p_period), v_treatment$n$);
  if v_def is null then raise exception 'create_invoice: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  -- 3. the sales tax statement
  v_def := pg_temp.anchor_replace(v_def,
    $o$v_lines, public.vat_tax_point(p_period));$o$,
    $n$v_lines, public.workspace_vat_tax_point(p_workspace_id, p_period));$n$);
  if v_def is null then raise exception 'create_invoice: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  -- 4. the components of each rate
  v_def := pg_temp.anchor_replace(v_def,
    $o$gross - net, public.vat_tax_point(p_period))$o$,
    $n$gross - net, public.workspace_vat_tax_point(p_workspace_id, p_period))$n$);
  if v_def is null then raise exception 'create_invoice: anchor 4 is not found exactly once' using errcode = 'P0001'; end if;
  -- 5. and 6. the exemption reason of a 0 % rate, tested and stated
  v_def := pg_temp.anchor_replace(v_def,
    $o$p_workspace_id, public.vat_tax_point(p_period)) <> ''$o$,
    $n$p_workspace_id, public.workspace_vat_tax_point(p_workspace_id, p_period)) <> ''$n$);
  if v_def is null then raise exception 'create_invoice: anchor 5 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$p_workspace_id, public.vat_tax_point(p_period)))$o$,
    $n$p_workspace_id, public.workspace_vat_tax_point(p_workspace_id, p_period)))$n$);
  if v_def is null then raise exception 'create_invoice: anchor 6 is not found exactly once' using errcode = 'P0001'; end if;
  if position('public.vat_tax_point(' in v_def) > 0 then
    raise exception 'create_invoice: a reading of the database''s tax point is left' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1223);
