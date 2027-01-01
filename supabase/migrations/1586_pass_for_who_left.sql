-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release hears one more refusal of the code DKO07, which it has words for)
--
-- A pass is not sold at the till to somebody who left the business, because they can book nothing with it.
--
--   * session_pass_holder_require is asked where a sale is issued, before anything is numbered: a class pass, prepaid half-days and a
--     day package need a holder who has not left. Goods and other services are sold to them as before. It is asked before the card is
--     charged and never again once it paid, as every other rule of a sale: what was paid is handed out or given back.
--   * A sale a till made without a connection holds no customer. When it holds a pass, the refusal is kept with the sale, like any other
--     refusal of the counter: its basket and its cash stay in the till session it was made in, and the sales after it are taken. Until
--     now that one sale stopped the whole hand-over, each time it was tried.

-- the text p_old of a function replaced by p_new; it stops unless p_old stands in it exactly once
create or replace function pg_temp.reword(p_function text, p_old text, p_new text) returns void language plpgsql as $fn$
declare
  v_def text := pg_get_functiondef(p_function::regprocedure);
begin
  if length(v_def) - length(replace(v_def, p_old, '')) <> length(p_old) then
    raise exception 'the text to replace does not stand exactly once in %: %', p_function, left(p_old, 120) using errcode = 'P0001';
  end if;
  execute replace(v_def, p_old, p_new);
end;
$fn$;

create function public.session_pass_holder_require(p_sale public.counter_receipts) returns void
language plpgsql stable security definer set search_path to 'public' as $fn$
begin
  if exists (select 1 from public.members m where m.id = p_sale.financial_subject_id and m.workspace_id = p_sale.workspace_id and m.status = 'exited')
     and exists (select 1 from public.counter_receipt_lines l
                   join public.session_entitlement_products p on p.workspace_id = l.workspace_id and p.catalogue_item_id = l.item_id and p.active
                  where l.workspace_id = p_sale.workspace_id and l.receipt_id = p_sale.id
                    and case when p.legacy is null then public.feature_effective(p_sale.workspace_id, 'sessionPasses')
                             else public.use_catalogue_on(p_sale.workspace_id) end) then
    perform public.refuse('DKO07', '{"reason": "holder_left"}'::jsonb, 'a pass is not sold to somebody who left');
  end if;
end;
$fn$;
comment on function public.session_pass_holder_require(public.counter_receipts) is
  'Refuses a counter sale that hands a pass to somebody who left the business: they can book nothing with it.';
revoke execute on function public.session_pass_holder_require(public.counter_receipts) from public, anon, authenticated;

do $do$
begin
  perform pg_temp.reword('public.counter_receipt_issue(uuid, uuid, uuid, uuid, integer, jsonb, boolean)',
    $a$    raise exception 'this business names a customer on every sale' using errcode = 'DKL05';
  end if;
$a$, $a$    raise exception 'this business names a customer on every sale' using errcode = 'DKL05';
  end if;
  if not p_paid then
    perform public.session_pass_holder_require(v_rec);
  end if;
$a$);
  perform pg_temp.reword('public.counter_offline_sync_v1(uuid, uuid, timestamp with time zone, jsonb)',
    $a$the DK codes of the counter and the stock); anything$a$, $a$the DK codes of the counter, the stock and the passes); anything$a$);
  perform pg_temp.reword('public.counter_offline_sync_v1(uuid, uuid, timestamp with time zone, jsonb)',
    $a$or sqlstate 'DKN01' then$a$, $a$or sqlstate 'DKN01' or sqlstate 'DKO07' then$a$);
end;
$do$;

select public.set_deskilo_schema_version(1586);
