-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one nullable column; an app of the last release sends no kind, its lines are stored without one as before, and it
--  ignores the new key of bank_statement_lines_v1; import_bank_statement_v2 and bank_statement_lines_v1 patched at
--  anchors)
--
-- #5205 PR 0 -- a bank line keeps its kind. The readers already read what the bank's label names a movement (a
-- transfer, an instant transfer, a direct debit, a returned direct debit, a card payment, a cheque, a cash withdrawal,
-- a fee: BankLineKind, bank_label_kinds.dart) and the preview shows it, but the import dropped it. The app now sends
-- it as the line's 'kind', by its name; import_bank_statement_v2 stores it (import_bank_statement_v1 passes through
-- it) and bank_statement_lines_v1 returns it. A name of another shape is stored as none: the kind is what the file
-- said, never a reason to refuse a statement. Neither the line's hash nor the movement's includes it, so the same
-- file twice still adds nothing, and the same movement with and without a kind is the same movement.
--
-- The kind changes no state, no match and no posting: it is read by the person who decides the line, and by the
-- later commands of #5205 that propose a pair first by it.
--
-- Refusals: none new.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── the line: its kind ──────────────────────────────────────────────────────
-- audience: all row readers (what the bank's label named the movement, read by whoever reads the line)
alter table public.bank_statement_lines
  add column kind text check (kind is null or kind ~ '^[a-z][A-Za-z]{0,39}$');

-- ── the import stores it ────────────────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.import_bank_statement_v2(uuid, uuid, jsonb, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$       end_to_end_id, remittance, line_hash, movement_hash, state, resembles_line_id)
$o$,
    $n$       end_to_end_id, remittance, line_hash, movement_hash, state, resembles_line_id, kind)
$n$);
  if v_def is null then raise exception 'import_bank_statement_v2: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$       case when v_like is null then 'open' else 'review' end, v_like);
$o$,
    $n$       case when v_like is null then 'open' else 'review' end, v_like,
       -- #5205: the kind the bank's label named, by its name; another shape is stored as none.
       case when v_line ->> 'kind' ~ '^[a-z][A-Za-z]{0,39}$' then v_line ->> 'kind' end);
$n$);
  if v_def is null then raise exception 'import_bank_statement_v2: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.import_bank_statement_v2(uuid, uuid, jsonb, jsonb) from public, anon;
grant execute on function public.import_bank_statement_v2(uuid, uuid, jsonb, jsonb) to authenticated;

-- ── the lines return it ─────────────────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.bank_statement_lines_v1(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$      'end_to_end_id', l.end_to_end_id, 'remittance', l.remittance,
$o$,
    $n$      'end_to_end_id', l.end_to_end_id, 'remittance', l.remittance,
      'kind', l.kind,
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1211);
