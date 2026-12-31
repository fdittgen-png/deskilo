-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A number that has used all its digits gets one more digit.
--
--   * number_sequence_format fills a number up to the digits of its series and never shortens it: after 9999 comes 10000. A series
--     narrowed to fewer digits than its counter has goes on in the same way. No number that was issued changes.
--   * The close of a day names the first and the last receipt by the time they were issued, not by their text: 10000 comes after 9999.
--   * The label of an order without a number of its own is filled up in the same way.
--   * What a stored configuration would change says beforehand which number series cannot be taken in, by the two rules
--     import_workspace_configuration refuses them with: number_date (less of the date than on numbers already issued) and
--     number_pair (starting again more often than the date shows).

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- the text p_def with the one place that p_pattern names replaced by p_new, whatever its blanks; null unless it is there exactly once
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text) returns text language plpgsql as $fn$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$fn$;

-- restates 1533
create or replace function public.number_sequence_format(p_workspace_id uuid, p_seq public.number_sequences, p_value bigint, p_at timestamptz default null)
returns text language sql stable as $function$
  select p_seq.prefix
      || case p_seq.date_part
           when 'year'       then to_char(coalesce(p_at, public.business_now(p_workspace_id)) at time zone coalesce(w.timezone,'UTC'), 'YYYY') || '-'
           when 'year_month' then to_char(coalesce(p_at, public.business_now(p_workspace_id)) at time zone coalesce(w.timezone,'UTC'), 'YYYY-MM') || '-'
           else '' end
      -- lpad cuts a text that is longer than asked for: the length is never less than that of the number
      || lpad(p_value::text, greatest(p_seq.digits, length(p_value::text)), '0')
      || p_seq.suffix
  from public.workspaces w where w.id = p_workspace_id;
$function$;

do $do$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.counter_day_close_v1(uuid, uuid, uuid, date)'::regprocedure),
    $a$'first', min(r.number), 'last', max(r.number))$a$,
    $a$'first', (array_agg(r.number order by r.finalized_at, r.number collate "C"))[1],
                                          'last', (array_agg(r.number order by r.finalized_at desc, r.number collate "C" desc))[1])$a$);
  if v_def is null then raise exception 'counter_day_close_v1 is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.stock_trace_step'::regproc),
    $a$lpad(o.number::text, 4, '0')$a$, $a$lpad(o.number::text, greatest(4, length(o.number::text)), '0')$a$);
  if v_def is null then raise exception 'stock_trace_step is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;

  v_def := pg_temp.place_replace(pg_get_functiondef('public.configuration_change_set(uuid, jsonb, text[], text)'::regprocedure),
    $a$v_out\s*:=\s*v_out\s*\|\|\s*jsonb_build_object\(\s*'key',\s*v_e->>'key',\s*'kind',\s*v_e->>'kind',$a$,
    $a$-- a number series that could issue a number twice is refused by the import: said here, before anybody applies it
    if (v_e->'tables') ? 'number_sequences' then
      select coalesce(jsonb_agg(i.value || case
               when i.value->>'op' = 'remove' then '{}'::jsonb
               when not public.number_sequence_pair_valid(i.value#>>'{after,date_part}', i.value#>>'{after,reset}')
                 then '{"attention": true, "reason": "number_pair"}'::jsonb
               when q.next_value > 1
                    and public.number_sequence_date_rank(coalesce(i.value#>>'{after,date_part}', q.date_part)) < public.number_sequence_date_rank(q.date_part)
                    and coalesce(i.value#>>'{after,prefix}', q.prefix) = q.prefix
                    and coalesce(i.value#>>'{after,suffix}', q.suffix) = q.suffix
                 then '{"attention": true, "reason": "number_date"}'::jsonb
               else '{}'::jsonb end order by i.ord), '[]'::jsonb)
        into v_items
        from jsonb_array_elements(v_items) with ordinality i(value, ord)
        left join public.number_sequences q on q.workspace_id = p_to and q.journal = i.value#>>'{after,journal}';
    end if;

    v_out := v_out || jsonb_build_object('key', v_e->>'key', 'kind', v_e->>'kind',$a$);
  if v_def is null then raise exception 'configuration_change_set is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;
end
$do$;

select public.set_deskilo_schema_version(1570);
