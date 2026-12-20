-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (member_statement patched at one anchor, its parameters and its answer's shape unchanged; an app of the last release
--  reads the same statement, whose accessory rates are now the ones in force on the workspace's day)
--
-- The accessory supplement of a member's statement is priced on the workspace's day, the same day create_invoice
-- taxes on.
--
-- member_statement chose the rate of each accessory slice (accessory_supplement_by_rate) and the accessory default at
-- vat_tax_point(period): the least of the period's last day and the database's day (UTC). invoice_lines_for copies
-- those percents into its accessories lines, and create_invoice taxes the period on the workspace's day
-- (workspace_vat_tax_point, 1223). Near midnight a workspace far from UTC showed an accessories line at another day's
-- rate than the one its invoice is taxed on: a version beginning on the workspace's day was missed east of UTC, one
-- beginning on its next day was taken west of it. The statement now reads workspace_vat_tax_point(workspace, period).
--
-- member_statement was last restated whole in 1213 and has taken no anchored patch since: one anchor is patched here.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.member_statement(uuid, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$    v_tax_point := public.vat_tax_point(p_period);$o$,
    $n$    -- The workspace's day, the tax point create_invoice takes for the same period: on the database's day (UTC) a
    -- workspace far from UTC priced its accessories, near midnight, at another day's rate than its invoice's.
    v_tax_point := public.workspace_vat_tax_point(v_member.workspace_id, p_period);$n$);
  if v_def is null then raise exception 'member_statement: the tax point anchor is not found exactly once' using errcode = 'P0001'; end if;
  -- a second reading of the database's day would price another part of the statement on it
  if position('public.vat_tax_point(' in v_def) > 0 then
    raise exception 'member_statement: a reading of the database''s tax point is left' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1236);
