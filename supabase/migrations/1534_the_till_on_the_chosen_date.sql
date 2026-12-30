-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- The till of a test business follows its chosen date: receipts, corrections, returns, the close of a day, an exemption that ends.
-- A signing unit has a clock of its own, which is real, so everything that is held against it stays real too.

-- What a function asks for: every now() of it becomes the time of its business. The number of places is part of the line: a function
-- that somebody changed meanwhile stops here instead of being changed in half.
create or replace function pg_temp.on_business_time(p_moment text, p_functions text) returns void language plpgsql as $fn$
declare
  f text;
  v_name text;
  v_places integer;
  v_def text;
begin
  foreach f in array string_to_array(p_functions, ', ') loop
    v_name := split_part(f, ' ', 1);
    v_places := split_part(f, ' ', 2)::integer;
    select pg_get_functiondef(p.oid) into strict v_def from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_name;
    if (length(v_def) - length(replace(v_def, 'now()', ''))) <> v_places * length('now()') then
      raise exception '%: not % places that ask for the time', v_name, v_places using errcode = 'DKG11';
    end if;
    execute replace(v_def, 'now()', 'public.business_now(' || p_moment || ')');
  end loop;
end
$fn$;
revoke execute on function pg_temp.on_business_time(text, text) from public, anon;

do $times$
declare r record;
begin
  for r in select * from (values
('p_workspace_id', 'counter_exemption_grant_v1 1, counter_commissioning_state 1, counter_goods_return_v1 2, counter_invoice_payment_reverse_v1 4, counter_invoice_payment_v1 3, counter_line_prices 1, counter_offline_sync_v1 1, counter_receipt_correct_v1 2, counter_receipt_finalize_v1 5, counter_session_close_v1 1, counter_tender_resolve_v1 1, sell_guest_pass 1, till_book_receipts 1'),
  ('v_event.workspace_id', 'counter_invoice_part_confirm 2'),
  ('c.workspace_id', 'use_catalogue_counter_sell 2')
  ) t(moment, functions) loop
    perform pg_temp.on_business_time(r.moment, r.functions);
  end loop;
end
$times$;

-- Both kinds of time in one function, told apart by the line: a line with the pattern keeps real time and says why.
create or replace function pg_temp.by_line(p_function text, p_moment text, p_business integer, p_pattern text, p_real integer, p_reason text) returns void language plpgsql as $fn$
declare
  v text;
  v_lines text[];
  v_real integer := 0;
  v_business integer := 0;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  v_lines := string_to_array(v, E'\n');
  for i in 1 .. array_length(v_lines, 1) loop
    if v_lines[i] !~ '(now|clock_timestamp)\(\)' then continue; end if;
    if v_lines[i] ~ p_pattern then
      v_lines[i] := v_lines[i] || ' -- real time: ' || p_reason;
      v_real := v_real + 1;
    else
      v_business := v_business + (length(v_lines[i]) - length(replace(v_lines[i], 'now()', ''))) / length('now()');
      v_lines[i] := replace(v_lines[i], 'now()', 'public.business_now(' || p_moment || ')');
    end if;
  end loop;
  if v_real <> p_real or v_business <> p_business then
    raise exception '%: % lines keep real time and % places change', p_function, v_real, v_business using errcode = 'DKG11';
  end if;
  execute array_to_string(v_lines, E'\n');
end
$fn$;
select pg_temp.by_line('counter_tse_begin_v1', '', 0, 'now', 2, 'the signing unit has its own clock');
select pg_temp.by_line('counter_tse_lifecycle_touch', '', 0, 'now', 1, 'the signing unit has its own clock');
select pg_temp.by_line('counter_tse_outage_reopen_v1', '', 0, 'now', 1, 'an outage lasts real hours');
select pg_temp.by_line('counter_tse_outage_state', '', 0, 'now', 1, 'an outage lasts real hours');
select pg_temp.by_line('counter_tse_record_v1', '', 0, 'now', 2, 'an outage lasts real hours');

select public.set_deskilo_schema_version(1534);
