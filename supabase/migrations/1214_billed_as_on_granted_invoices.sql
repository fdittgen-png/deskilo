-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (my_finance_overview_v2 patched at two asserted anchors, its empty parameter list and its grant unchanged; each
-- invoice row answers one more key. An app of the last release ignores it and titles a billed card as before.)
--
-- #4950 -- a customer who reads a debtor's invoices through a billing access is told whose invoices they are.
-- Each row read through a grant (`access: billing_grant`) answers `billed_as`: the debtor's name as the seller keeps
-- it in `billing_parties`, computed as `billing_access_preview_v1` computes it before the grant is accepted (0910):
-- the company, then the first and last name, null when the record names nobody or there is no record. A row of the
-- account's own membership answers null: it is the account's own debt.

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
  v_def text := pg_get_functiondef('public.my_finance_overview_v2()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$
           case when mem.user_id = auth.uid() then 'member' else 'billing_grant' end as access,
$o$,
    $n$
           case when mem.user_id = auth.uid() then 'member' else 'billing_grant' end as access,
           -- #4950 -- whose debt a row read through a grant is, as the seller names the debtor.
           case when mem.user_id = auth.uid() then null
                else (select nullif(btrim(concat_ws(' ', nullif(b.company, ''),
                                    nullif(btrim(concat_ws(' ', b.first_name, b.last_name)), ''))), '')
                        from public.billing_parties b where b.member_id = i.member_id) end as billed_as,
$n$);
  if v_def is null then
    raise exception '#4950: anchor 1 of my_finance_overview_v2 is not where expected' using errcode = 'P0001';
  end if;
  v_def := pg_temp.anchor_replace(v_def, $o$
           'financial_subject_id', a.financial_subject_id, 'access', a.access,
$o$,
    $n$
           'financial_subject_id', a.financial_subject_id, 'access', a.access, 'billed_as', a.billed_as,
$n$);
  if v_def is null then
    raise exception '#4950: anchor 2 of my_finance_overview_v2 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;
revoke execute on function public.my_finance_overview_v2() from public, anon;
grant execute on function public.my_finance_overview_v2() to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1214);
