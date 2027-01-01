-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A number that has used all its digits gets one more digit.
--
--   * number_sequence_format fills a number up to the digits of its series and never shortens it: after 9999 comes 10000. A series
--     narrowed to fewer digits than its counter has goes on in the same way. No number that was issued changes.
--   * document_number_key puts numbers in the order of their series, where their text would put 10000 before 9999. Whatever names a
--     first or a last number, or lists the numbers of a day, asks it. A day of a till that is not closed yet has no number: the VAT
--     return and the books call it by the receipt issued first, by the time, as before.
--   * The close of a day and its entry in the books name the first and the last receipt as the series counts them
--     (counter_receipt_range).
--   * The label of an order without a number of its own is filled up in the same way.
--   * What a stored configuration would change says beforehand which number series cannot be taken in, by the two rules
--     import_workspace_configuration refuses them with: number_date (less of the date than on numbers already issued) and
--     number_pair (starting again more often than the date shows).

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- restates 0164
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

revoke execute on function public.number_sequence_format(uuid, public.number_sequences, bigint, timestamptz) from public, anon, authenticated;

-- The order of document numbers, as a text that compares byte by byte (collate "C"): a run of digits counts by its value, everything
-- else letter by letter, so 10000 comes after 9999 and 2027-0001 after 2026-10000. DocumentNumber of the app keeps the same order.
create function public.document_number_key(p_number text) returns text language sql immutable set search_path to 'public' as $function$
  select coalesce(string_agg(case when p.part[1] ~ '^[0-9]' then lpad(length(d.digits)::text, 3, '0') || d.digits else p.part[1] end, '' order by p.n), '')
    from regexp_matches(p_number, '[0-9]+|[^0-9]+', 'g') with ordinality p(part, n)
   cross join lateral (select coalesce(nullif(ltrim(p.part[1], '0'), ''), '0') as digits) d;
$function$;
revoke execute on function public.document_number_key(text) from public, anon, authenticated;

-- How many receipts p_receipts are, the first and the last of them. Two tills that sell at the same moment get their numbers one
-- after the other, whoever began first, so the number decides and not the time. Only another prefix is another series: the first is of
-- the series that began first, the last of the one that was used last.
create function public.counter_receipt_range(p_receipts uuid[]) returns jsonb language sql stable set search_path to 'public' as $function$
  select jsonb_build_object('count', count(*),
                            'first', (array_agg(r.number order by r.began, r.key collate "C"))[1],
                            'last', (array_agg(r.number order by r.ended desc, r.key collate "C" desc))[1])
    from (select x.number, public.document_number_key(x.number) as key,
                 min(x.finalized_at) over series as began, max(x.finalized_at) over series as ended
            from public.counter_receipts x where x.id = any (p_receipts)
          window series as (partition by regexp_replace(x.number, '[0-9]+', '#', 'g'))) r;
$function$;
revoke execute on function public.counter_receipt_range(uuid[]) from public, anon, authenticated;

-- restates 0909: 3 of 115 lines change
CREATE OR REPLACE FUNCTION public.counter_day_close_v1(p_workspace_id uuid, p_request_id uuid, p_site_id uuid, p_business_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_site_key text := coalesce(p_site_id::text, '');
  v_today date;
  v_open record;
  v_sessions uuid[];
  v_report jsonb;
  v_number text;
  v_close public.counter_day_closes;
  v_tz text;
  v_result jsonb;
begin
  v_me := public.counter_finance_actor(p_workspace_id);
  if p_request_id is null or p_business_date is null then
    raise exception 'a day is closed with a request id and its date' using errcode = 'DKN02';
  end if;
  v_today := public.workspace_today(p_workspace_id);
  if p_business_date > v_today then
    raise exception 'a day is closed after it has begun' using errcode = 'DKL14', detail = jsonb_build_object('reason', 'future')::text;
  end if;
  if p_site_id is not null and not exists (select 1 from public.sites s where s.id = p_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'not a site of this business' using errcode = 'DKL14', detail = jsonb_build_object('reason', 'site_unknown')::text;
  end if;
  v_digest := md5(v_site_key || '|' || p_business_date::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_day_close', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- serialised per business: two day closes (and the sessions they read) never interleave
  perform pg_advisory_xact_lock(hashtextextended('counter_day_close:' || p_workspace_id::text, 0));
  if exists (select 1 from public.counter_day_closes c where c.workspace_id = p_workspace_id and c.site_key = v_site_key and c.business_date = p_business_date) then
    raise exception 'this day is already closed' using errcode = 'DKL14', detail = jsonb_build_object('reason', 'day_closed')::text;
  end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_tz := coalesce(nullif(v_tz, ''), 'UTC');
  -- a till of the site that is still open since that day or before refuses it, naming the till (a session opened later is another day's)
  select t.id, t.name into v_open from public.counter_tills t
   join public.counter_till_sessions s on s.till_id = t.id and s.state = 'open'
   where t.workspace_id = p_workspace_id and (p_site_id is null or t.site_id = p_site_id)
     and (s.opened_at at time zone v_tz)::date <= p_business_date
   order by t.name limit 1;
  if v_open.id is not null then
    raise exception 'a till is still open' using errcode = 'DKL14',
      detail = jsonb_build_object('reason', 'till_open', 'till_id', v_open.id, 'name', v_open.name)::text;
  end if;
  select array_agg(s.id order by s.closed_at) into v_sessions
    from public.counter_till_sessions s join public.counter_tills t on t.id = s.till_id
   where s.workspace_id = p_workspace_id and s.state = 'closed' and s.day_close_id is null
     and (p_site_id is null or t.site_id = p_site_id)
     and (s.closed_at at time zone v_tz)::date = p_business_date;
  if v_sessions is null then
    raise exception 'nothing to close on this day' using errcode = 'DKL14', detail = jsonb_build_object('reason', 'nothing_to_close')::text;
  end if;
  v_report := jsonb_build_object(
    'version', 1,
    'business_date', p_business_date,
    'site_id', p_site_id,
    'sessions', (select jsonb_agg(jsonb_build_object(
        'session_id', s.id, 'till', t.name, 'opened_at', s.opened_at, 'closed_at', s.closed_at,
        'float_minor', s.float_minor::text, 'expected_minor', s.expected_minor::text, 'counted_minor', s.counted_minor::text,
        'difference_minor', s.difference_minor::text, 'difference_reason', s.difference_reason, 'banked_minor', s.banked_minor::text,
        'unresolved_card_minor', s.unresolved_card_minor::text)
        || case when s.closed_with_unsent then jsonb_build_object('closed_with_unsent', true,
             'unsent_count', s.unsent_count::text, 'unsent_minor', s.unsent_minor::text) else '{}'::jsonb end
        || public.counter_second_person_told(case when s.difference_approved_by_member_id is not null
             then jsonb_build_object('approved_by', s.difference_approved_by_member_id)
             when s.difference_decided_alone then '{"decided_alone": true}'::jsonb else '{}'::jsonb end) order by s.closed_at)
        from public.counter_till_sessions s join public.counter_tills t on t.id = s.till_id where s.id = any (v_sessions)),
    'differences_minor', (select coalesce(sum(s.difference_minor), 0)::text from public.counter_till_sessions s where s.id = any (v_sessions)),
    'sales_by_rate', (select coalesce(jsonb_agg(jsonb_build_object('percent', g.pct, 'category', g.cat, 'gross_minor', g.gross::text, 'net_minor', g.net::text, 'tax_minor', g.tax::text) order by g.pct desc, g.cat), '[]'::jsonb)
        from (select (b ->> 'percent')::numeric pct, b ->> 'category' cat, sum((b ->> 'gross_minor')::bigint) gross, sum((b ->> 'net_minor')::bigint) net, sum((b ->> 'tax_minor')::bigint) tax
                from public.counter_receipts r, jsonb_array_elements(r.frozen -> 'tax_breakdown') b
               where r.till_session_id = any (v_sessions) and r.state = 'finalized' and r.kind = 'sale' group by 1, 2) g),
    'sales_by_tender', (select coalesce(jsonb_object_agg(g.kind, g.amount::text), '{}'::jsonb)
        from (select t.kind, sum(t.amount_minor) amount from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
               where r.till_session_id = any (v_sessions) and r.state = 'finalized' and r.kind = 'sale' and t.state = 'accepted' group by 1) g),
    'sales_total_minor', (select coalesce(sum(r.total_minor), 0)::text from public.counter_receipts r where r.till_session_id = any (v_sessions) and r.state = 'finalized' and r.kind = 'sale'),
    'deposits_returned_minor', (select coalesce(-sum(l.gross_minor), 0)::text from public.counter_receipt_lines l join public.counter_receipts r on r.id = l.receipt_id
        where r.till_session_id = any (v_sessions) and r.state = 'finalized' and r.kind = 'sale' and l.frozen ->> 'kind' = 'deposit_return'),
    'receipts', public.counter_receipt_range(array(select r.id from public.counter_receipts r
        where r.till_session_id = any (v_sessions) and r.state = 'finalized' and r.kind = 'sale')),
    -- scoped to THESE sessions: a correction and a refund of another way than cash belong to the session the original receipt was sold in
    -- (a cash refund carries its own session); what is refunded of a receipt after its day was closed is in no closed report
    'scope', jsonb_build_object('sales', 'sessions', 'cash_refunds', 'sessions', 'other_refunds', 'original_receipt_session', 'corrections', 'original_receipt_session'),
    'corrections', (select jsonb_build_object('count', count(*), 'total_minor', coalesce(sum(r.total_minor), 0)::text)
        from public.counter_receipts r join public.counter_receipts o on o.id = r.corrects_receipt_id and o.workspace_id = r.workspace_id
        where r.workspace_id = p_workspace_id and r.kind = 'correction' and r.state = 'finalized' and o.till_session_id = any (v_sessions)),
    'refunds', (select coalesce(jsonb_object_agg(g.kind, g.amount::text), '{}'::jsonb)
        from (select f.kind, sum(f.amount_minor) amount from public.counter_refunds f
               left join public.counter_receipts c on c.id = f.receipt_id and c.workspace_id = f.workspace_id
               left join public.counter_receipts o on o.id = c.corrects_receipt_id and o.workspace_id = f.workspace_id
               where f.workspace_id = p_workspace_id
                 and ((f.kind = 'cash' and f.till_session_id = any (v_sessions))
                      or (f.kind <> 'cash' and o.till_session_id = any (v_sessions))) group by 1) g),
    'paid_in_minor', (select coalesce(sum(e.amount_minor), 0)::text from public.counter_cash_entries e where e.session_id = any (v_sessions) and e.kind = 'paid_in'),
    'paid_out_minor', (select coalesce(sum(e.amount_minor), 0)::text from public.counter_cash_entries e where e.session_id = any (v_sessions) and e.kind = 'paid_out'),
    'cash_entries', (select coalesce(jsonb_agg(jsonb_build_object('kind', e.kind, 'amount_minor', e.amount_minor::text, 'reason', e.reason,
                                                                    'purchase_document_id', e.purchase_document_id) order by e.created_datetime), '[]'::jsonb)
        from public.counter_cash_entries e where e.session_id = any (v_sessions)));
  v_number := public.next_document_number(p_workspace_id, 'day_close');
  insert into public.counter_day_closes (workspace_id, site_key, business_date, number, report, closed_by_member_id)
  values (p_workspace_id, v_site_key, p_business_date, v_number, v_report, v_me) returning * into v_close;
  update public.counter_till_sessions set day_close_id = v_close.id where id = any (v_sessions);
  v_result := jsonb_build_object('day_close_id', v_close.id, 'number', v_number, 'report', v_report, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_day_close', v_digest, v_result);
end;
$function$;
revoke execute on function public.counter_day_close_v1(uuid, uuid, uuid, date) from public, anon;

-- restates 0230: 18 of 182 lines change
CREATE OR REPLACE FUNCTION public.configuration_change_set(p_to uuid, p_snapshot jsonb, p_entities text[], p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_dst jsonb;
  v_src_ws jsonb := coalesce(p_snapshot->'workspace', '{}'::jsonb);
  v_src_t jsonb := coalesce(p_snapshot->'tables', '{}'::jsonb);
  v_e jsonb;
  v_k text;
  v_items jsonb;
  v_out jsonb := '[]'::jsonb;
  v_row jsonb;
  v_other jsonb;
  v_cmp jsonb;
  v_after jsonb;
  v_key text;
  v_r record;
  v_has_default boolean;
begin
  if p_mode not in ('mirror', 'merge') then
    raise exception 'unknown change-set mode %', p_mode using errcode = 'DKN02';
  end if;
  v_dst := public.export_entities(p_to, p_entities);
  v_has_default := exists (select 1 from jsonb_array_elements(coalesce(v_dst->'tables'->'vat_rates', '[]'::jsonb)) d
                            where coalesce((d.value->>'is_default')::boolean, false));

  for v_e in select value from jsonb_array_elements(public.deployable_entities()) loop
    if not ((v_e->>'key') = any (p_entities)) then continue; end if;
    v_items := '[]'::jsonb;

    for v_k in select jsonb_array_elements_text(v_e->'workspace_keys') loop
      -- A merge writes only the keys the snapshot carries.
      if p_mode = 'merge' and not v_src_ws ? v_k then continue; end if;
      v_after := v_src_ws->v_k;
      if p_mode = 'merge' and v_k = 'feature_flags' then
        v_after := public.imported_feature_flags(v_after);
      end if;
      -- what the business said it is stays: the import keeps it, so the preview says so
      if v_k like 'business\_%' and (coalesce(v_src_ws->>'business_kind', '') = ''
           or p_mode = 'merge' and coalesce(public.setup_main_kind(p_to), '') <> '') then
        if v_k = 'business_kind' and coalesce(v_after #>> '{}', '') not in ('', v_dst->'workspace'->>'business_kind') then
          v_items := v_items || jsonb_build_object('scope', 'workspace', 'op', 'change', 'key', v_k,
            'before', v_dst->'workspace'->v_k, 'after', v_dst->'workspace'->v_k, 'attention', true, 'reason', 'kept_here');
        end if;
        continue;
      end if;
      if v_k = 'lexicon' then
        v_after := public.imported_lexicon(v_dst->'workspace'->'lexicon', v_after, p_mode);
      end if;
      if v_k = 'branding' then
        v_after := public.imported_branding(v_dst->'workspace'->'branding', v_after, p_mode);
      end if;
      if v_after is distinct from (v_dst->'workspace'->v_k) then
        v_items := v_items || jsonb_build_object('scope', 'workspace', 'op', 'change', 'key', v_k,
          'before', v_dst->'workspace'->v_k, 'after', v_after, 'attention', false);
      end if;
    end loop;

    if (v_e->>'key') = 'floor_plan' then
      for v_r in select s.key, s.data, d.data as other
                   from public.floor_plan_rows(v_src_t->'floor_plan') s
                   left join public.floor_plan_rows(v_dst->'tables'->'floor_plan') d on d.key = s.key loop
        if v_r.other is null then
          v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'add', 'key', v_r.key,
            'before', null, 'after', v_r.data, 'attention', false);
        elsif p_mode = 'mirror' then
          if v_r.other <> v_r.data then
            v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'change', 'key', v_r.key,
              'before', v_r.other, 'after', v_r.data, 'attention', false);
          end if;
        else
          -- A blank background and an absent key leave the target's alone.
          v_cmp := v_r.data;
          if coalesce(v_cmp->>'background', '') = '' then v_cmp := v_cmp - 'background'; end if;
          if not (v_r.other @> v_cmp) then
            v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'change', 'key', v_r.key,
              'before', v_r.other, 'after', v_r.data, 'attention', false);
          end if;
        end if;
      end loop;
      if p_mode = 'mirror' then
        for v_r in select d.key, d.data from public.floor_plan_rows(v_dst->'tables'->'floor_plan') d
                   where not exists (select 1 from public.floor_plan_rows(v_src_t->'floor_plan') s where s.key = d.key) loop
          v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'remove', 'key', v_r.key,
            'before', v_r.data, 'after', null, 'attention', false);
        end loop;
      end if;
    else
      for v_k in select jsonb_array_elements_text(v_e->'tables') loop
        if p_mode = 'merge' and not v_src_t ? v_k then continue; end if;
        -- the import leaves alone what the source does not carry at all
        if not v_src_t ? v_k and (v_k in ('business_settings', 'workspace_setup_journeys', 'session_settings') or exists (
             select 1 from jsonb_array_elements(public.configuration_row_spec()) s where s.value->>'table' = v_k)) then continue; end if;
        if v_k = 'session_settings' then
          v_items := v_items || public.configuration_session_weeks(p_to, v_src_t->v_k, p_mode, false);
          continue;
        end if;
        if v_k = 'workspace_setup_journeys' then
          v_items := v_items || public.configuration_setup_items(p_to, v_src_t->v_k);
          continue;
        end if;
        if public.configuration_rows_keyed(v_src_t->v_k) then
          v_items := v_items || public.configuration_rows_items_beside(p_to, v_k, v_src_t->v_k, p_mode, v_src_t);
          continue;
        end if;

        -- A fee schedule is one setting: compared and replaced whole.
        if p_mode = 'merge' and v_k = 'fee_bands' then
          if jsonb_array_length(coalesce(v_src_t->'fee_bands', '[]'::jsonb)) > 0
             and (select jsonb_agg(b.value order by (b.value->>'from_pct')::int) from jsonb_array_elements(v_src_t->'fee_bands') b)
                 is distinct from
                 (select jsonb_agg(b.value order by (b.value->>'from_pct')::int) from jsonb_array_elements(coalesce(v_dst->'tables'->'fee_bands', '[]'::jsonb)) b) then
            v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'replace', 'key', 'fee_bands',
              'before', v_dst->'tables'->'fee_bands', 'after', v_src_t->'fee_bands',
              'attention', jsonb_array_length(coalesce(v_dst->'tables'->'fee_bands', '[]'::jsonb)) > 0,
              'reason', 'fee_schedule_replaced_whole');
          end if;
          continue;
        end if;

        for v_row in select value from jsonb_array_elements(coalesce(v_src_t->v_k, '[]'::jsonb)) loop
          v_key := public.entity_row_key(v_k, v_row);
          v_other := null;
          select value into v_other from jsonb_array_elements(coalesce(v_dst->'tables'->v_k, '[]'::jsonb)) o
           where public.entity_row_key(v_k, o.value) = v_key limit 1;
          if v_other is null then
            v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'add', 'key', v_key,
              'before', null, 'after', v_row, 'attention', false);
          elsif p_mode = 'mirror' then
            if v_other <> v_row then
              v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'change', 'key', v_key,
                'before', v_other, 'after', v_row, 'attention', false);
            end if;
          elsif (v_e->>'merge_policy') <> 'additive' then
            v_cmp := v_row;
            if v_k = 'vat_rates' and v_has_default then v_cmp := v_cmp - 'is_default'; end if;
            if not (v_other @> v_cmp) then
              v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'change', 'key', v_key,
                'before', v_other, 'after', v_row, 'attention', false);
            end if;
          end if;
        end loop;

        if p_mode = 'mirror' then
          for v_row in select value from jsonb_array_elements(coalesce(v_dst->'tables'->v_k, '[]'::jsonb)) loop
            v_key := public.entity_row_key(v_k, v_row);
            if not exists (select 1 from jsonb_array_elements(coalesce(v_src_t->v_k, '[]'::jsonb)) s
                            where public.entity_row_key(v_k, s.value) = v_key) then
              v_items := v_items || jsonb_build_object('scope', 'row', 'op', 'remove', 'key', v_key,
                'before', v_row, 'after', null, 'attention', false);
            end if;
          end loop;
        end if;
      end loop;
    end if;

    -- a number series that could issue a number twice is refused by the import: said here, before anybody applies it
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

    v_out := v_out || jsonb_build_object('key', v_e->>'key', 'kind', v_e->>'kind',
      'group', v_e->>'group', 'merge_policy', v_e->>'merge_policy', 'items', v_items);
  end loop;
  return jsonb_build_object('mode', p_mode, 'entities', v_out);
end;
$function$;
revoke execute on function public.configuration_change_set(uuid, jsonb, text[], text) from public, anon;

-- One place each in functions that stay as they are otherwise. A function somebody changed meanwhile stops here.
do $do$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    -- the label of an order without a number of its own
    (1, 'public.stock_trace_step(uuid, public.stock_movements)',
      $a$lpad(o.number::text, 4, '0')$a$,
      $a$lpad(o.number::text, greatest(4, length(o.number::text)), '0')$a$),
    -- a day of the till in the books: its first and last receipt
    (2, 'public.till_postings(uuid, uuid, date, date, text, text, text, boolean, datemultirange)',
      $a$jsonb_build_object('first', (array_agg(x.number order by x.finalized_at, x.number collate "C"))[1],
                                      'last', (array_agg(x.number order by x.finalized_at desc, x.number collate "C" desc))[1], 'count', count(*))$a$,
      $a$public.counter_receipt_range(array_agg(x.id))$a$),
    -- card takings that arrived: the first close of their day
    (3, 'public.till_deposit_postings(uuid, uuid, date, date, text, boolean)',
      $a$select min(c.number collate "C") from public.counter_till_sessions s
                       join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
                      where s.workspace_id = m.workspace_id and s.till_id = m.till_id and c.business_date = m.day)$a$,
      $a$select c.number from public.counter_till_sessions s
                       join public.counter_day_closes c on c.workspace_id = s.workspace_id and c.id = s.day_close_id
                      where s.workspace_id = m.workspace_id and s.till_id = m.till_id and c.business_date = m.day
                      order by public.document_number_key(c.number) collate "C" limit 1)$a$),
    -- lists of a day's numbers
    (4, 'public.goods_proofs_missing_v1(uuid)',
      $a$order by w.day, i.number collate "C"$a$,
      $a$order by w.day, public.document_number_key(i.number) collate "C", i.number collate "C"$a$),
    (5, 'public.period_check_till(jsonb, uuid, uuid, date, date, text)',
      $a$order by g.day, g.number collate "C"$a$,
      $a$order by g.day, public.document_number_key(g.number) collate "C", g.number collate "C"$a$),
    (6, 'public.period_check_postings(uuid, uuid, date, date, text, datemultirange)',
      $a$order by y.period_from, y.day, y.number, y.id$a$,
      $a$order by y.period_from, y.day, public.document_number_key(y.number) collate "C", y.number, y.id$a$),
    (7, 'public.till_in_returns_v1(uuid, date, date)',
      $a$order by o.day, o.number collate "C", o.reason$a$,
      $a$order by o.day, public.document_number_key(o.number) collate "C", o.number collate "C", o.reason$a$),
    (8, 'public.till_vat_days_v1(uuid, date, date)',
      $a$order by l.day, l.own is not null, l.number collate "C",$a$,
      $a$order by l.day, l.own is not null, public.document_number_key(l.number) collate "C", l.number collate "C",$a$),
    (9, 'public.till_vat_days_v1(uuid, date, date)',
      $a$order by r.day, r.number collate "C"$a$,
      $a$order by r.day, public.document_number_key(r.number) collate "C", r.number collate "C"$a$),
    (10, 'public.till_receipts_issued_v1(uuid, date, date)',
      $a$order by r.day, r.number collate "C"$a$,
      $a$order by r.day, public.document_number_key(r.number) collate "C", r.number collate "C"$a$),
    (11, 'public.order_payments_left_out_v1(uuid, date, date)',
      $a$order by le.occurred_on, o.reference, a.payment_id$a$,
      $a$order by le.occurred_on, public.document_number_key(o.reference) collate "C", o.reference, a.payment_id$a$),
    (12, 'public.accounting_transfers_v1(uuid, date, date)',
      $a$order by d.event_date, d.document_number, d.document_kind$a$,
      $a$order by d.event_date, public.document_number_key(d.document_number) collate "C", d.document_number, d.document_kind$a$),
    (13, 'public.accounting_transfers_v1(uuid, date, date)',
      $a$order by d.event_date desc, d.document_number$a$,
      $a$order by d.event_date desc, public.document_number_key(d.document_number) collate "C", d.document_number$a$)
  ) t(n, fn, was, becomes) order by n loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(r.fn::regprocedure), r.was, r.becomes);
    if v_def is null then raise exception '% is not as expected (place %)', r.fn, r.n using errcode = 'DKN02'; end if;
    execute v_def;
  end loop;
end
$do$;

select public.set_deskilo_schema_version(1574);
