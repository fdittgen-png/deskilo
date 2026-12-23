-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- An invoice is late from the day after its due day.
--
--   * On the due day its state is "due_today": no reminder level is due, no days overdue are counted, and nothing is sent
--     automatically. The day after, it is "overdue" by one day and the first reminder is due.
--   * Every figure and every reminder that reads this state follows: what is overdue, the automatic reminders, the summary
--     of a person's businesses.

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
    pg_get_functiondef('public.invoice_dunning_state_core(uuid, timestamptz)'::regprocedure),
    $o$    when v_today < v_mat.due_on then 'pre_due'$o$,
    $n$    when v_today < v_mat.due_on then 'pre_due'
    when v_today = v_mat.due_on then 'due_today'$n$);
  if v_def is null then
    raise exception 'an anchor of invoice_dunning_state_core is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1320);
