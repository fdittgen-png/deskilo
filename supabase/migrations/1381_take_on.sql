-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new tables, new functions, two new settings; an app of the last release sees nothing of them)
--
-- A business that moves from another system brings its customers, suppliers, items and opening stock from files.
--
--   * take_on_batches: one row per file: its kind, name, SHA-256, state and counts. The same file is one batch.
--   * take_on_rows: one row per line: its key in the old system, its values, the verdict (accepted, refused with the
--     reason, known because its key was brought before), what it resembles, and the record made of it.
--     No client writes either table; a file is read by whoever may write what it brings, and never by an assistant.
--   * take_on_columns_v1 names the columns of a kind; take_on_guard and take_on_may ask the guards of the real writers.
--   * take_on_stage_v1 takes a file in: unknown columns refuse it, a line that repeats an earlier one is refused.
--   * take_on_check_v1 runs the real writer for the next 200 lines, takes each back, and keeps what the writer said.
--   * take_on_apply_v1 writes the next 200 accepted lines and keeps the record of each, so a line is written once.
--   * take_on_write is the one place that calls the writers. The file adds one rule of its own: an item that has an
--     opening at a place does not get a second one from a file.
--   * take_on_values_purge empties the values of the lines after the days the business set, take_on_values_erase those
--     of a customer in the moment the customer is erased (erase_my_membership and one_time_customer_release call it).
--   * settings take_on.max_rows, the lines one file may have, and take_on.keep_days, the days its values are kept.
--
-- Nobody becomes a member, gets a message or can sign in through a file: a customer is made as one made by hand is.

-- ── settings ─────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('take_on.max_rows', 'int', '10000'::jsonb, 1, 50000, 'rows', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'take_on_stage_v1', 'How many lines a file with customers, suppliers, items or opening stock from another system may have. A longer file is refused as a whole; it is split before it is brought.'),
('take_on.keep_days', 'int', '30'::jsonb, 1, 90, 'days', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'data from another system', 'How many days the values of the lines of such a file are kept. After that they are emptied; the key in the old system, the outcome and the record made stay.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── the files and their lines ────────────────────────────────────────────────────────────────────────────

create table public.take_on_batches (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  kind text not null check (kind in ('customers', 'suppliers', 'items', 'stock')),
  file_name text not null check (char_length(file_name) between 1 and 255),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  state text not null default 'staged' check (state in ('staged', 'applying', 'applied', 'undone')),
  counts jsonb not null default '{}'::jsonb check (jsonb_typeof(counts) = 'object'),
  brought_at timestamptz not null default now(),
  emptied_at timestamptz,
  unique (workspace_id, kind, sha256),
  unique (workspace_id, id)
);
select public.ensure_system_columns('take_on_batches');
select public.ensure_table_guards('public.take_on_batches',
  array['manageBillingCustomers', 'manageBilling', 'managePurchases', 'manageStock']);

create table public.take_on_rows (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  batch_id uuid not null,
  line int not null check (line >= 1),
  key text not null default '' check (char_length(key) <= 1000),
  data jsonb default '{}'::jsonb check (jsonb_typeof(data) = 'object'),
  verdict text check (verdict in ('accepted', 'refused', 'known')),
  refusal jsonb check (jsonb_typeof(refusal) = 'object'),
  remarks jsonb default '[]'::jsonb check (jsonb_typeof(remarks) = 'array'),
  record_id uuid,
  applied_at timestamptz,
  foreign key (workspace_id, batch_id) references public.take_on_batches (workspace_id, id) on delete cascade,
  unique (batch_id, line),
  constraint take_on_rows_refusal_given check ((verdict is not distinct from 'refused') = (refusal is not null)),
  constraint take_on_rows_known_record check (verdict is distinct from 'known' or record_id is not null),
  constraint take_on_rows_record_of_verdict check (record_id is null or (verdict is not null and verdict <> 'refused')),
  constraint take_on_rows_applied_record check (applied_at is null or record_id is not null)
);
select public.ensure_system_columns('take_on_rows');
select public.ensure_table_guards('public.take_on_rows',
  array['manageBillingCustomers', 'manageBilling', 'managePurchases', 'manageStock']);
create index take_on_rows_unchecked on public.take_on_rows (batch_id, line) where verdict is null;
create index take_on_rows_brought on public.take_on_rows (workspace_id, key) where verdict = 'accepted' and record_id is not null;
create index take_on_rows_record on public.take_on_rows (record_id) where record_id is not null;

comment on table public.take_on_batches is
  'The files a business brings from another system, each once per kind. Written by the take_on functions only.';
comment on table public.take_on_rows is
  'The lines of a file brought from another system, with the verdict on each and the record made of it. Written by the take_on functions only.';
comment on column public.take_on_batches.brought_at is
  'When the values of the lines came in: the day the file was brought, or brought again after they were emptied. take_on.keep_days counts from here.';
comment on column public.take_on_batches.emptied_at is
  'When the values of the lines were emptied after their days; empty as long as they are kept.';
comment on column public.take_on_rows.key is
  'The number or name of the record in the old system. For stock the JSON array [item, place], which are its key together. Empty when the line has none.';
comment on column public.take_on_rows.data is
  'The values of the line as the file has them, each a text. Null once they are emptied: after take_on.keep_days, or with the customer they describe.';
comment on column public.take_on_rows.refusal is
  'Why the line is refused: code, message and, where they are known, field, reason and the earlier line it repeats. The message goes with the values.';
comment on column public.take_on_rows.remarks is
  'What the line resembles: [{alike: name | email, record_id}], at most five. Never a refusal. Null once the values are emptied.';
comment on column public.take_on_rows.record_id is
  'The record made of the line; of a known line the record its key was brought as before.';

-- ── what a file holds, and who may bring it ──────────────────────────────────────────────────────────────

-- The columns a file of a kind may have, in the order of the template. Staging and the app's template both read it.
create function public.take_on_columns_v1(p_kind text)
returns text[] language plpgsql stable set search_path = public as $fn$
declare
  v_columns text[] := case p_kind
    when 'customers' then array['key', 'company', 'courtesy', 'first_name', 'last_name', 'vat_id', 'legal_id', 'email',
                                'phone', 'street', 'postal_code', 'city', 'subdivision', 'country_code', 'capacity']
    when 'suppliers' then array['key', 'name', 'vat_id', 'number', 'contact', 'street', 'postal_code', 'city',
                                'subdivision', 'country_code']
    when 'items' then array['key', 'name', 'unit', 'price', 'vat_rate', 'barcode', 'home_place']
    when 'stock' then array['item', 'place', 'quantity', 'unit', 'unit_cost', 'lot'] end;
begin
  if public.mcp_is_delegated() then
    perform public.refuse('DKU02', null, 'files are brought in the app, not by an assistant');
  end if;
  if v_columns is null then
    perform public.refuse('DKG11', '{"field": "kind", "reason": "unknown"}'::jsonb, 'a file brings customers, suppliers, items or stock');
  end if;
  return v_columns;
end;
$fn$;
revoke execute on function public.take_on_columns_v1(text) from public, anon;
grant execute on function public.take_on_columns_v1(text) to authenticated;

-- Refuses whoever may not write what a file of this kind brings, in the words of the writer's own guard, and every
-- assistant: the guard of the suppliers does not ask for that itself.
create function public.take_on_guard(p_workspace uuid, p_kind text)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  if auth.uid() is null then
    perform public.refuse('DKN01', null, 'whoever brings a file is signed in');
  end if;
  if public.mcp_is_delegated() then
    perform public.refuse('DKU02', null, 'files are brought in the app, not by an assistant');
  end if;
  case p_kind
    when 'customers' then perform public.billing_manage_guard(p_workspace);
    when 'suppliers' then perform public.supplier_guard(p_workspace);
    when 'items' then
      perform public.stock_config_actor(p_workspace);
      perform public.command_actor(p_workspace, 'manageServices', null, 'not allowed to create an item');
    when 'stock' then
      perform public.stock_config_actor(p_workspace);
      perform public.command_actor(p_workspace, 'approveStockAdjustments', null, 'an opening is made by someone who may approve adjustments');
    else
      perform public.take_on_any_guard(p_workspace);
      perform public.refuse('DKG11', '{"field": "kind", "reason": "unknown"}'::jsonb, 'a file brings customers, suppliers, items or stock');
  end case;
end;
$fn$;
revoke execute on function public.take_on_guard(uuid, text) from public, anon, authenticated;

-- Whether the caller may bring a file of this kind, and so read one: take_on_guard as a yes or no, for the read policy.
create function public.take_on_may(p_workspace uuid, p_kind text)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.take_on_guard(p_workspace, p_kind);
  return true;
exception
  when sqlstate 'DKN01' or sqlstate 'DKG01' or sqlstate 'DKG11' or sqlstate 'DKU02' then return false;
end;
$fn$;
revoke execute on function public.take_on_may(uuid, text) from public, anon;
grant execute on function public.take_on_may(uuid, text) to authenticated;

-- Refuses whoever may bring none of the four kinds here. A kind or a file that is not known is said only to somebody
-- who may bring one.
create function public.take_on_any_guard(p_workspace uuid)
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  if not exists (select 1 from unnest(array['customers', 'suppliers', 'items', 'stock']) k where public.take_on_may(p_workspace, k)) then
    perform public.refuse('DKN01', null, 'not allowed to bring a file here');
  end if;
end;
$fn$;
revoke execute on function public.take_on_any_guard(uuid) from public, anon, authenticated;

-- The guards of the tables let in whoever holds one of the four rights; which files that person sees goes by the kind.
create policy take_on_batches_kind on public.take_on_batches as restrictive for select to authenticated
  using (public.take_on_may(workspace_id, kind));
-- Asked once for all lines, not once per line: the files the reader sees decide, by the policies above.
create policy take_on_rows_of_batch on public.take_on_rows as restrictive for select to authenticated
  using (batch_id in (select b.id from public.take_on_batches b));

-- ── helpers ──────────────────────────────────────────────────────────────────────────────────────────────

-- A name as it is compared with others: without case, spaces and punctuation. "ACME, Ltd." is like "Acme Ltd".
create function public.take_on_alike(p_name text)
returns text language sql immutable set search_path = public as $fn$
  select regexp_replace(lower(coalesce(p_name, '')), '[^[:alnum:]]+', '', 'g');
$fn$;
revoke execute on function public.take_on_alike(text) from public, anon, authenticated;

-- What is kept of a refusal of a writer: its code and message, and field and reason where its detail names them. Any
-- other detail is left out, because a table's own check writes the whole record into it.
create function public.take_on_refusal(p_code text, p_message text, p_detail text)
returns jsonb language plpgsql immutable set search_path = public as $fn$
declare
  v_detail jsonb;
begin
  begin
    v_detail := nullif(p_detail, '')::jsonb;
  exception when invalid_text_representation then v_detail := null;
  end;
  return jsonb_strip_nulls(jsonb_build_object('code', p_code, 'message', p_message,
    'field', v_detail ->> 'field', 'reason', v_detail ->> 'reason'));
end;
$fn$;
revoke execute on function public.take_on_refusal(text, text, text) from public, anon, authenticated;

-- Counts the lines of a file by their verdict, keeps the counts with the file and answers it as the app reads it: left
-- is how many lines are still to be checked, to_write how many are accepted and not written yet.
create function public.take_on_answer(p_batch uuid)
returns jsonb language sql security definer set search_path = public as $fn$
  update public.take_on_batches b set counts = c.counts
    from (select jsonb_build_object('rows', count(*), 'accepted', count(*) filter (where r.verdict = 'accepted'),
                   'refused', count(*) filter (where r.verdict = 'refused'),
                   'known', count(*) filter (where r.verdict = 'known')) counts,
                 count(*) filter (where r.verdict is null) unchecked,
                 count(*) filter (where r.verdict = 'accepted' and r.record_id is null) unwritten
            from public.take_on_rows r where r.batch_id = p_batch) c
   where b.id = p_batch
  returning jsonb_build_object('batch_id', b.id, 'kind', b.kind, 'file_name', b.file_name, 'state', b.state,
                               'counts', b.counts, 'left', c.unchecked, 'to_write', c.unwritten);
$fn$;
revoke execute on function public.take_on_answer(uuid) from public, anon, authenticated;

-- One file at a time for a business, until the transaction ends: whoever takes a file in or writes one waits here, so
-- two files with the same key are never written at the same moment. Taken before the file's own row, by everyone alike.
create function public.take_on_alone(p_workspace uuid)
returns void language sql security definer set search_path = public as $fn$
  select pg_advisory_xact_lock(hashtextextended('take_on:' || p_workspace::text, 0));
$fn$;
revoke execute on function public.take_on_alone(uuid) from public, anon, authenticated;

-- The file a call works on, asked for by someone who may bring its kind and held until the end: two calls at once work
-- on it one after the other. p_alone also keeps every other file of the business waiting.
create function public.take_on_batch_held(p_workspace uuid, p_batch uuid, p_alone boolean)
returns public.take_on_batches language plpgsql security definer set search_path = public as $fn$
declare
  b public.take_on_batches;
begin
  if auth.uid() is null then
    perform public.refuse('DKN01', null, 'whoever works on a file is signed in');
  end if;
  select * into b from public.take_on_batches where id = p_batch and workspace_id = p_workspace;
  if b.id is not null then
    perform public.take_on_guard(p_workspace, b.kind);
    if p_alone then perform public.take_on_alone(p_workspace); end if;
    select * into b from public.take_on_batches where id = p_batch and workspace_id = p_workspace for update;
  end if;
  if b.id is null then
    perform public.take_on_any_guard(p_workspace);
    perform public.refuse('DKG11', '{"field": "batch", "reason": "unknown"}'::jsonb, 'this file is not known here');
  end if;
  return b;
end;
$fn$;
revoke execute on function public.take_on_batch_held(uuid, uuid, boolean) from public, anon, authenticated;

-- Marks those of the named lines as known whose key another file of the business has brought, with the record made then.
-- A file that was taken back brought nothing. What a file says once more about a customer who has left is not kept.
create function public.take_on_known(p_batch public.take_on_batches, p_rows uuid[])
returns void language sql security definer set search_path = public as $fn$
  update public.take_on_rows n
     set verdict = 'known', record_id = k.record_id,
         data = case when not k.gone then n.data end, remarks = case when not k.gone then n.remarks end
    from (select distinct on (o.key) o.key, o.record_id,
                 p_batch.kind = 'customers' and not exists (select 1 from public.members m
                                                             where m.id = o.record_id and m.status <> 'exited') gone
            from public.take_on_rows o join public.take_on_batches ob on ob.id = o.batch_id
           where o.workspace_id = p_batch.workspace_id and o.verdict = 'accepted' and o.record_id is not null
             and o.batch_id <> p_batch.id and ob.kind = p_batch.kind and ob.state <> 'undone'
             and o.key in (select w.key from public.take_on_rows w where w.id = any (p_rows))
           order by o.key, o.applied_at desc nulls last, o.id) k
   where n.id = any (p_rows) and n.key = k.key;
$fn$;
revoke execute on function public.take_on_known(public.take_on_batches, uuid[]) from public, anon, authenticated;

-- Refuses a file whose lines still to be worked on have lost their values after the days: it is brought again first.
create function public.take_on_values_guard(p_batch uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  if exists (select 1 from public.take_on_rows where batch_id = p_batch and data is null and record_id is null
                and verdict is distinct from 'refused') then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "values_gone"}'::jsonb,
      'the values of this file are not kept any more: bring the file again');
  end if;
end;
$fn$;
revoke execute on function public.take_on_values_guard(uuid) from public, anon, authenticated;

-- ── a file is taken in ───────────────────────────────────────────────────────────────────────────────────

-- Refuses a file that cannot be read as one of its kind: no lines or too many, a line that is not an object of texts,
-- or columns nobody knows, all of them named at once. Beside its columns a line may say in "line" where it stands in the
-- person's own table, so that a refusal names the row they see there: every line of the file or none, and each number
-- above the one before.
create function public.take_on_file_guard(p_workspace uuid, p_kind text, p_rows jsonb)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_max int := (public.setting_value(p_workspace, 'take_on.max_rows') #>> '{}')::int;
  v_count int;
  v_line int;
  v_unknown jsonb;
begin
  if coalesce(jsonb_typeof(p_rows), '') <> 'array' then
    perform public.refuse('DKG11', '{"field": "rows", "reason": "malformed"}'::jsonb, 'a file is a list of lines');
  end if;
  v_count := jsonb_array_length(p_rows);
  if v_count = 0 then
    perform public.refuse('DKG11', '{"field": "rows", "reason": "empty"}'::jsonb, 'the file has no lines');
  elsif v_count > v_max then
    perform public.refuse('DKG11', jsonb_build_object('field', 'rows', 'reason', 'too_many', 'rows', v_count, 'max', v_max),
      format('the file has %s lines, at most %s are taken', v_count, v_max));
  end if;
  select min(n) into v_line from jsonb_array_elements(p_rows) with ordinality t(e, n)
   where case when jsonb_typeof(e) = 'object'
              then exists (select 1 from jsonb_each(e) v where jsonb_typeof(v.value) <> 'string') else true end;
  if v_line is not null then
    perform public.refuse('DKG11', jsonb_build_object('field', 'rows', 'reason', 'malformed', 'line', v_line),
      format('line %s is not a line of texts', v_line));
  end if;
  select min(n) into v_line
    from (select n, e ->> 'line' line, lag(e ->> 'line') over (order by n) line_before, bool_or(e ? 'line') over () numbered
            from jsonb_array_elements(p_rows) with ordinality t(e, n)) x
   where numbered and case when line !~ '^[1-9][0-9]{0,6}$' or line is null then true
                           when line_before ~ '^[1-9][0-9]{0,6}$' then line::int <= line_before::int else false end;
  if v_line is not null then
    perform public.refuse('DKG11', jsonb_build_object('field', 'rows', 'reason', 'malformed', 'line', v_line),
      format('line %s has no number above the one before', v_line));
  end if;
  select jsonb_agg(k order by k collate "C") into v_unknown
    from (select distinct k from jsonb_array_elements(p_rows) e, jsonb_object_keys(e) k
           where k <> 'line' and k <> all (public.take_on_columns_v1(p_kind))) x;
  if v_unknown is not null then
    perform public.refuse('DKG11', jsonb_build_object('field', 'rows', 'reason', 'unknown_columns', 'columns', v_unknown),
      'the file has columns that are not known: ' || (select string_agg(c, ', ') from jsonb_array_elements_text(v_unknown) c));
  end if;
end;
$fn$;
revoke execute on function public.take_on_file_guard(uuid, text, jsonb) from public, anon, authenticated;

-- Writes the lines of a file. A line without a key is refused, and so is the later one of two lines that name the same
-- key, VAT number, supplier number or barcode: the refusal names the first. In a stock file, item and place are the key.
-- A line that is there already gets its values back when they were emptied before a record was made of it, and is judged
-- anew; every other line stays as it is.
create function public.take_on_rows_store(p_batch public.take_on_batches, p_rows jsonb)
returns void language sql security definer set search_path = public as $fn$
  with entered as (
    select coalesce((t.e ->> 'line')::int, t.n::int) line, t.e - 'line' data,
           btrim(coalesce(t.e ->> case when p_batch.kind = 'stock' then 'item' else 'key' end, '')) name,
           btrim(coalesce(t.e ->> 'place', '')) place,
           -- "FR 40 303 265 045" and "fr40303265045" are one number; "n/a" on two lines is none
           case when t.e ->> 'vat_id' ~ '[0-9]' then upper(public.take_on_alike(t.e ->> 'vat_id')) end vat,
           nullif(btrim(t.e ->> 'number'), '') supplier_number,
           nullif(btrim(t.e ->> 'barcode'), '') barcode
      from jsonb_array_elements(p_rows) with ordinality t(e, n)
  ), first as (
    select e.*,
           min(line) over (partition by name, place) name_line,
           case when vat is not null then min(line) over (partition by vat) end vat_line,
           case when supplier_number is not null then min(line) over (partition by supplier_number) end number_line,
           case when barcode is not null then min(line) over (partition by barcode) end barcode_line
      from entered e
  ), judged as (
    select f.*, j.*
      from first f
      cross join lateral (select
        case when p_batch.kind = 'stock' then 'item' else 'key' end key_field) k
      left join lateral (
        select x.field, x.reason, x.first_line
          from (values (1, name = '', k.key_field, 'missing', null::int),
                       (2, char_length(name) > 100, k.key_field, 'too_long', null),
                       (3, char_length(place) > 500, 'place', 'too_long', null),
                       (4, name_line < line, k.key_field, 'repeated', name_line),
                       (5, vat_line < line, 'vat_id', 'repeated', vat_line),
                       (6, number_line < line, 'number', 'repeated', number_line),
                       (7, barcode_line < line, 'barcode', 'repeated', barcode_line)) x(rank, holds, field, reason, first_line)
         where x.holds order by x.rank limit 1) j on true
  )
  insert into public.take_on_rows (workspace_id, batch_id, line, key, data, verdict, refusal)
  select p_batch.workspace_id, p_batch.id, line,
         case when p_batch.kind = 'stock' and name <> '' then jsonb_build_array(left(name, 100), left(place, 500))::text
              else left(name, 100) end,
         data, case when reason is not null then 'refused' end,
         case when reason is not null then jsonb_strip_nulls(jsonb_build_object(
           'code', 'DKG11', 'field', field, 'reason', reason, 'line', first_line,
           'message', case reason when 'missing' then 'the line has no ' || field
                                  when 'too_long' then 'the ' || field || ' is too long'
                                  else 'the ' || field || ' stands in line ' || first_line || ' already' end)) end
    from judged
  on conflict (batch_id, line) do update
     set data = excluded.data, verdict = excluded.verdict, refusal = excluded.refusal, remarks = '[]'::jsonb
   where take_on_rows.data is null and take_on_rows.record_id is null and take_on_rows.key = excluded.key;
$fn$;
revoke execute on function public.take_on_rows_store(public.take_on_batches, jsonb) from public, anon, authenticated;

-- Gives a file that is brought again the values back which it lost after its days: to the lines without a record alone,
-- which are then checked anew. The fingerprint comes from the app, so the lines are compared with those kept.
create function public.take_on_rows_refill(p_batch public.take_on_batches, p_rows jsonb)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  if not exists (select 1 from public.take_on_rows where batch_id = p_batch.id and data is null and record_id is null) then
    return;
  end if;
  perform public.take_on_file_guard(p_batch.workspace_id, p_batch.kind, p_rows);
  if jsonb_array_length(p_rows) = (select count(*) from public.take_on_rows where batch_id = p_batch.id) then
    perform public.take_on_rows_store(p_batch, p_rows);
  end if;
  if exists (select 1 from public.take_on_rows where batch_id = p_batch.id and data is null and record_id is null) then
    perform public.refuse('DKG11', '{"field": "rows", "reason": "other_file"}'::jsonb,
      'these are not the lines the file with this fingerprint had');
  end if;
  update public.take_on_batches
     set brought_at = now(), emptied_at = null, state = case state when 'applied' then 'applying' else state end
   where id = p_batch.id;
end;
$fn$;
revoke execute on function public.take_on_rows_refill(public.take_on_batches, jsonb) from public, anon, authenticated;

-- Takes a file in: its lines as they are, before anything is asked of the writers. The same file again answers the
-- batch it became the first time. Answers the file with its counts and how many lines are still to be checked.
create function public.take_on_stage_v1(p_workspace uuid, p_request_id uuid, p_kind text, p_file_name text,
                                        p_sha256 text, p_rows jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_hash text := lower(btrim(coalesce(p_sha256, '')));
  v_name text := btrim(coalesce(p_file_name, ''));
  b public.take_on_batches;
begin
  perform public.take_on_guard(p_workspace, p_kind);
  v_done := public.command_request_begin(p_workspace, p_request_id, 'take_on_stage',
    md5(jsonb_build_array(p_kind, v_name, v_hash, p_rows)::text));
  -- the request keeps the file's id alone: its counts have moved on since
  if v_done is not null then
    return public.take_on_answer((v_done ->> 'batch_id')::uuid) || '{"replayed": true}'::jsonb;
  end if;
  if v_hash !~ '^[0-9a-f]{64}$' then
    perform public.refuse('DKG11', '{"field": "sha256", "reason": "malformed"}'::jsonb, 'the fingerprint of the file is a SHA-256 in hex');
  end if;
  if char_length(v_name) not between 1 and 255 then
    perform public.refuse('DKG11', '{"field": "file_name", "reason": "malformed"}'::jsonb, 'the file needs a name of 1 to 255 characters');
  end if;
  perform public.take_on_alone(p_workspace);
  select * into b from public.take_on_batches where workspace_id = p_workspace and kind = p_kind and sha256 = v_hash;
  if b.id is null then
    perform public.take_on_file_guard(p_workspace, p_kind, p_rows);
    insert into public.take_on_batches (workspace_id, kind, file_name, sha256)
    values (p_workspace, p_kind, v_name, v_hash) returning * into b;
    perform public.take_on_rows_store(b, p_rows);
  else
    perform public.take_on_rows_refill(b, p_rows);
  end if;
  perform public.command_request_end(p_workspace, p_request_id, jsonb_build_object('batch_id', b.id));
  return public.take_on_answer(b.id);
end;
$fn$;
revoke execute on function public.take_on_stage_v1(uuid, uuid, text, text, text, jsonb) from public, anon;
grant execute on function public.take_on_stage_v1(uuid, uuid, text, text, text, jsonb) to authenticated;

-- ── a line is written, or tried ──────────────────────────────────────────────────────────────────────────

-- A number of a file: digits, and with a point at most so many decimals. Null when the field is empty; anything else,
-- a comma, a sign or a currency, is refused with the field's name.
create function public.take_on_decimal(p_text text, p_field text, p_decimals int)
returns numeric language plpgsql immutable set search_path = public as $fn$
declare
  v_text text := btrim(coalesce(p_text, ''));
begin
  if v_text = '' then return null; end if;
  if v_text !~ '^[0-9]{1,12}(\.[0-9]+)?$' or char_length(split_part(v_text, '.', 2)) > p_decimals then
    perform public.refuse('DKG11', jsonb_build_object('field', p_field, 'reason', 'malformed'),
      format('the %s is a number with a point and at most %s decimals', p_field, p_decimals));
  end if;
  return v_text::numeric;
end;
$fn$;
revoke execute on function public.take_on_decimal(text, text, int) from public, anon, authenticated;

-- How many decimals the money of a business has.
create function public.take_on_money_digits(p_workspace uuid)
returns int language sql stable security definer set search_path = public as $fn$
  select public.currency_minor_digits(w.currency_code) from public.workspaces w where w.id = p_workspace;
$fn$;
revoke execute on function public.take_on_money_digits(uuid) from public, anon, authenticated;

-- The place a file names: the one with this code, else the one with this whole path, its codes separated by " › " as
-- the app shows it or by "/". Null when the field is empty; a text that names none, or several, is refused.
create function public.take_on_place(p_workspace uuid, p_text text, p_field text)
returns uuid language plpgsql stable security definer set search_path = public as $fn$
declare
  v_text text := btrim(coalesce(p_text, ''));
  v_found uuid[];
begin
  if v_text = '' then return null; end if;
  select array_agg(l.id) into v_found from public.stock_locations l
   where l.workspace_id = p_workspace and l.active and l.code = v_text and not public.stock_place_is_virtual(l.id);
  if v_found is null then
    -- a code may hold a "/" itself, so both sides are brought to one spelling instead of taking the text apart
    select array_agg(l.id) into v_found from public.stock_locations l
     where l.workspace_id = p_workspace and l.active and not public.stock_place_is_virtual(l.id)
       and replace(l.address_path, chr(31), '/') = regexp_replace(v_text, '\s*[›/]\s*', '/', 'g');
  end if;
  if v_found is null then
    perform public.refuse('DKG11', jsonb_build_object('field', p_field, 'reason', 'unknown'), 'no place has this code or path');
  elsif cardinality(v_found) > 1 then
    perform public.refuse('DKG11', jsonb_build_object('field', p_field, 'reason', 'ambiguous'),
      'several places have this code: name the whole path');
  end if;
  return v_found[1];
end;
$fn$;
revoke execute on function public.take_on_place(uuid, text, text) from public, anon, authenticated;

-- The rate a file names by its percentage. Null when the field is empty; a percentage no active rate of the business
-- has, or several have, is refused.
create function public.take_on_vat_rate(p_workspace uuid, p_text text)
returns uuid language plpgsql stable security definer set search_path = public as $fn$
declare
  v_percent numeric := public.take_on_decimal(p_text, 'vat_rate', 6);
  v_found uuid[];
begin
  if v_percent is null then return null; end if;
  select array_agg(r.id) into v_found from public.vat_rates r
   where r.workspace_id = p_workspace and r.active and r.percent = v_percent;
  if v_found is null then
    perform public.refuse('DKG11', '{"field": "vat_rate", "reason": "unknown"}'::jsonb, 'the business has no active rate of this percentage');
  elsif cardinality(v_found) > 1 then
    perform public.refuse('DKG11', '{"field": "vat_rate", "reason": "ambiguous"}'::jsonb, 'the business has several active rates of this percentage');
  end if;
  return v_found[1];
end;
$fn$;
revoke execute on function public.take_on_vat_rate(uuid, text) from public, anon, authenticated;

-- The item a stock file names: by the key it had in an item file that was written and not taken back, else by a
-- barcode, which may name one variant of it.
create function public.take_on_item(p_workspace uuid, p_text text, out item_id uuid, out variant_id uuid)
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_text text := btrim(coalesce(p_text, ''));
  v_found jsonb;
begin
  select r.record_id into item_id
    from public.take_on_rows r join public.take_on_batches b on b.id = r.batch_id
   where r.workspace_id = p_workspace and r.key = v_text and r.verdict = 'accepted' and r.record_id is not null
     and b.kind = 'items' and b.state <> 'undone'
   order by r.applied_at desc nulls last, r.id limit 1;
  if item_id is not null then return; end if;
  select c.item_id, c.variant_id into item_id, variant_id
    from public.item_codes c where c.workspace_id = p_workspace and c.code = v_text;
  if item_id is not null then return; end if;
  -- a barcode in another length of the same number is found as a scanner finds it
  v_found := public.stock_resolve_code_v1(p_workspace, v_text);
  if v_found ->> 'matched_by' in ('own_code', 'gtin', 'unit_code') then
    item_id := (v_found #>> '{item,id}')::uuid;
    variant_id := (v_found #>> '{variant,id}')::uuid;
  else
    perform public.refuse('DKG11', '{"field": "item", "reason": "unknown"}'::jsonb,
      'no item was brought with this key, and none has this barcode');
  end if;
end;
$fn$;
revoke execute on function public.take_on_item(uuid, text, out uuid, out uuid) from public, anon, authenticated;

-- Writes one line of an item file and answers the item's id.
create function public.take_on_write_item(p_row public.take_on_rows)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  d jsonb := p_row.data;
  v_digits int := public.take_on_money_digits(p_row.workspace_id);
begin
  return (public.create_stock_item_v1(p_row.workspace_id, p_row.id, jsonb_strip_nulls(jsonb_build_object(
    'name', d ->> 'name',
    'inventory_unit', d ->> 'unit',
    'price_cents', (public.take_on_decimal(d ->> 'price', 'price', v_digits) * 10::numeric ^ v_digits)::bigint,
    'vat_rate_id', public.take_on_vat_rate(p_row.workspace_id, d ->> 'vat_rate'),
    'barcode', d ->> 'barcode',
    'home_location_id', public.take_on_place(p_row.workspace_id, d ->> 'home_place', 'home_place')))) ->> 'item_id')::uuid;
end;
$fn$;
revoke execute on function public.take_on_write_item(public.take_on_rows) from public, anon, authenticated;

-- Writes one line of a stock file as one opening and answers the movement's id. The goods arrive as a new lot with what
-- they cost, or with the word that nobody knows it.
create function public.take_on_write_stock(p_row public.take_on_rows)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  w constant uuid := p_row.workspace_id;
  d jsonb := p_row.data;
  v_item record;
  v_place uuid := public.take_on_place(w, d ->> 'place', 'place');
  v_quantity numeric := public.take_on_decimal(d ->> 'quantity', 'quantity', 6);
  v_cost numeric := public.take_on_decimal(d ->> 'unit_cost', 'unit_cost', 6);
begin
  if v_place is null or v_quantity is null then
    perform public.refuse('DKG11', jsonb_build_object('field', case when v_place is null then 'place' else 'quantity' end, 'reason', 'missing'),
      'an opening needs a place and a quantity');
  end if;
  select * into v_item from public.take_on_item(w, d ->> 'item');
  -- held as the writer holds it: an opening typed at this moment is seen by the next question, or waits for this one
  perform 1 from public.services where id = v_item.item_id and workspace_id = w for update;
  -- what came in and went out again under the same reason was taken back, and may be brought anew
  if (select sum(case when m.to_location_id = v_place then m.quantity else -m.quantity end)
        from public.stock_movements m
       where m.workspace_id = w and m.item_id = v_item.item_id and m.variant_id is not distinct from v_item.variant_id
         and m.reason = 'opening' and v_place in (m.from_location_id, m.to_location_id)) > 0 then
    perform public.refuse('DKG11', '{"field": "place", "reason": "opening_exists"}'::jsonb,
      'this item has its opening at this place already');
  end if;
  return (public.stock_move_v1(w, p_row.id, jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
    'item_id', v_item.item_id, 'variant_id', v_item.variant_id, 'quantity', v_quantity::text,
    'unit', nullif(btrim(d ->> 'unit'), ''), 'from', public.stock_place(w, 'opening'), 'to', v_place,
    'new_lot', jsonb_build_object('code', nullif(btrim(d ->> 'lot'), '')) || case
      when v_cost is null then '{"cost_state": "unknown"}'::jsonb
      -- rounded here, once: a lot holds the cost of all of it, not of one piece
      else jsonb_build_object('total_cost_minor',
             round(v_cost * v_quantity * 10::numeric ^ public.take_on_money_digits(w))::bigint::text) end))),
    'opening') #>> '{movements,0,id}')::uuid;
end;
$fn$;
revoke execute on function public.take_on_write_stock(public.take_on_rows) from public, anon, authenticated;

-- Writes one line through the writer of its kind and answers the record's id. What the writer accepts is accepted; its
-- refusal goes up as it comes. Where the writer takes a request id it is the line's own, so a line written twice is one
-- record.
create function public.take_on_write(p_row public.take_on_rows)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_kind text;
  d jsonb := p_row.data;
begin
  select kind into v_kind from public.take_on_batches where id = p_row.batch_id;
  case v_kind
    when 'customers' then
      return (public.billing_customer_create_once(p_row.workspace_id, d, p_row.id, nullif(btrim(d ->> 'capacity'), '')) ->> 'id')::uuid;
    when 'suppliers' then
      return public.save_supplier(p_row.workspace_id, null, d ->> 'name', d ->> 'vat_id', null, d ->> 'street',
        d ->> 'postal_code', d ->> 'city', d ->> 'country_code', d ->> 'contact', d ->> 'number', d ->> 'subdivision');
    when 'items' then return public.take_on_write_item(p_row);
    when 'stock' then return public.take_on_write_stock(p_row);
  end case;
end;
$fn$;
revoke execute on function public.take_on_write(public.take_on_rows) from public, anon, authenticated;

-- Runs the writer for one line. With p_keep what it wrote stays and made is its record; without, everything it did is
-- taken back. The refusal is null when the line went through. A fault that says nothing about the line (a deadlock, no
-- memory, a missing table) is no verdict and goes up.
create function public.take_on_run(p_row public.take_on_rows, p_keep boolean, out made uuid, out refusal jsonb)
language plpgsql security definer set search_path = public as $fn$
declare
  v_written boolean := false;
  v_code text;
  v_message text;
  v_detail text;
begin
  begin
    made := public.take_on_write(p_row);
    -- what the tables ask at the end of a transaction is asked here: a line that is taken back never sees that end, and
    -- of the lines that stay one alone would undo all the others there
    set constraints all immediate;
    if not p_keep then
      v_written := true;
      raise exception 'taken back' using errcode = 'DKI02';
    end if;
    -- the writer of the next line counts on being asked at its end, not at every step
    set constraints all deferred;
  exception
    -- A state that ends in 000 stands for its whole class: every DK code, every refusal in words alone (P0), a value a
    -- column or a table does not take (22, 23), one too long for an index (54), and a right the writer asks for.
    when sqlstate 'DK000' or sqlstate 'P0000' or sqlstate '22000' or sqlstate '23000' or sqlstate '54000'
      or sqlstate '28000' or insufficient_privilege then
      -- a variable keeps its value when the block is taken back: only the raise above comes with v_written set
      made := null;
      if v_written then return; end if;
      get stacked diagnostics v_code = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail;
      refusal := public.take_on_refusal(v_code, v_message, v_detail);
  end;
end;
$fn$;
revoke execute on function public.take_on_run(public.take_on_rows, boolean, out uuid, out jsonb) from public, anon, authenticated;

-- Notes on the lines named which customers or suppliers of the business have a name or an e-mail address like theirs:
-- at most five per line, a help to whoever looks at the list. All lines at once, for one reading of the masters.
create function public.take_on_remark(p_workspace uuid, p_kind text, p_rows uuid[])
returns void language sql security definer set search_path = public as $fn$
  with entered as (
    select r.id, n.alike, n.value
      from public.take_on_rows r
      cross join lateral (values
        ('name', public.take_on_alike(r.data ->> case when p_kind = 'customers' then 'company' else 'name' end)),
        ('name', public.take_on_alike(concat(r.data ->> 'first_name', r.data ->> 'last_name'))),
        ('email', lower(btrim(r.data ->> case when p_kind = 'customers' then 'email' else 'contact' end)))) n(alike, value)
     where r.id = any (p_rows)
  ), held as (
    select p.member_id record_id, n.alike, n.value
      from public.billing_parties p
      cross join lateral (values ('name', public.take_on_alike(p.company)),
                                 ('name', public.take_on_alike(concat(p.first_name, p.last_name))),
                                 ('email', lower(btrim(p.email)))) n(alike, value)
     where p_kind = 'customers' and p.workspace_id = p_workspace
    union all
    select s.id, n.alike, n.value
      from public.suppliers s
      cross join lateral (values ('name', public.take_on_alike(s.name)), ('email', lower(btrim(s.contact)))) n(alike, value)
     where p_kind = 'suppliers' and s.workspace_id = p_workspace
  ), found as (
    select f.id, f.alike, f.record_id, row_number() over (partition by f.id order by f.alike, f.record_id) n
      from (select distinct e.id, h.alike, h.record_id from entered e join held h on h.alike = e.alike and h.value = e.value
             -- the contact of a supplier is a free text: only an address in it is compared
             where e.value <> '' and (e.alike = 'name' or e.value like '%@%')) f
  )
  update public.take_on_rows r set remarks = x.remarks
    from (select id, jsonb_agg(jsonb_build_object('alike', alike, 'record_id', record_id) order by n) remarks
            from found where n <= 5 group by id) x
   where r.id = x.id;
$fn$;
revoke execute on function public.take_on_remark(uuid, text, uuid[]) from public, anon, authenticated;

-- Checks the next 200 lines of a file: a line whose key was brought before is known, with its record; every other line
-- is tried by its writer. Nothing but the verdicts is kept. The app calls until left is 0.
create function public.take_on_check_v1(p_workspace uuid, p_batch uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  b public.take_on_batches := public.take_on_batch_held(p_workspace, p_batch, false);
  v_rows uuid[];
  r public.take_on_rows;
  v_refusal jsonb;
begin
  perform public.take_on_values_guard(b.id);
  select array_agg(x.id) into v_rows
    from (select id from public.take_on_rows where batch_id = b.id and verdict is null order by line limit 200) x;
  perform public.take_on_known(b, v_rows);
  perform public.take_on_remark(p_workspace, b.kind, v_rows);
  for r in select * from public.take_on_rows where id = any (v_rows) and verdict is null order by line loop
    select t.refusal into v_refusal from public.take_on_run(r, false) t;
    update public.take_on_rows set verdict = case when v_refusal is null then 'accepted' else 'refused' end, refusal = v_refusal
     where id = r.id;
  end loop;
  return public.take_on_answer(b.id);
end;
$fn$;
revoke execute on function public.take_on_check_v1(uuid, uuid) from public, anon;
grant execute on function public.take_on_check_v1(uuid, uuid) to authenticated;

-- ── the accepted lines are written ───────────────────────────────────────────────────────────────────────

-- Writes the next 200 accepted lines of a file whose every line has its verdict, and keeps the record of each in the
-- same moment, so a call sent twice writes nothing twice. A key another file wrote since the check is known now; a line
-- the writer refuses now is refused, and the others go through. The app calls until to_write is 0.
create function public.take_on_apply_v1(p_workspace uuid, p_batch uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  b public.take_on_batches := public.take_on_batch_held(p_workspace, p_batch, true);
  v_rows uuid[];
  r public.take_on_rows;
  v_done record;
begin
  if b.state = 'undone' then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "undone"}'::jsonb, 'this file was taken back');
  end if;
  perform public.take_on_values_guard(b.id);
  if exists (select 1 from public.take_on_rows where batch_id = b.id and verdict is null) then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "unchecked"}'::jsonb, 'some lines of this file are not checked yet');
  end if;
  select array_agg(x.id) into v_rows
    from (select id from public.take_on_rows
           where batch_id = b.id and verdict = 'accepted' and record_id is null order by line limit 200) x;
  perform public.take_on_known(b, v_rows);
  for r in select * from public.take_on_rows where id = any (v_rows) and verdict = 'accepted' order by line loop
    select * into v_done from public.take_on_run(r, true);
    update public.take_on_rows
       set verdict = case when v_done.refusal is null then 'accepted' else 'refused' end, refusal = v_done.refusal,
           record_id = v_done.made, applied_at = case when v_done.refusal is null then now() end
     where id = r.id;
  end loop;
  update public.take_on_batches
     set state = case when exists (select 1 from public.take_on_rows
                                    where batch_id = b.id and verdict = 'accepted' and record_id is null)
                      then 'applying' else 'applied' end
   where id = b.id;
  return public.take_on_answer(b.id);
end;
$fn$;
revoke execute on function public.take_on_apply_v1(uuid, uuid) from public, anon;
grant execute on function public.take_on_apply_v1(uuid, uuid) to authenticated;

-- ── the values go ────────────────────────────────────────────────────────────────────────────────────────

-- Empties the values of the files brought longer ago than their business keeps them, and answers of how many lines. The
-- key, the verdict and the record stay, and of a refusal what names it: a writer's message can repeat what was typed.
create function public.take_on_values_purge()
returns integer language plpgsql security definer set search_path = public as $fn$
declare
  v_batches uuid[];
  v_lines integer;
begin
  -- a file somebody works on at this moment waits for the next day
  select array_agg(x.id) into v_batches
    from (select b.id from public.take_on_batches b
           where b.emptied_at is null
             and b.brought_at < now() - make_interval(days => (public.setting_value(b.workspace_id, 'take_on.keep_days') #>> '{}')::int)
             for update skip locked) x;
  update public.take_on_rows r
     set data = null, remarks = null,
         refusal = (select jsonb_object_agg(e.key, e.value) from jsonb_each(r.refusal) e where e.key in ('code', 'field', 'reason', 'line'))
   where r.batch_id = any (v_batches);
  get diagnostics v_lines = row_count;
  update public.take_on_batches set emptied_at = now() where id = any (v_batches);
  return v_lines;
end;
$fn$;
revoke execute on function public.take_on_values_purge() from public, anon, authenticated;
grant execute on function public.take_on_values_purge() to service_role;

do $cron$
begin
  create extension if not exists pg_cron;
  perform cron.unschedule('deskilo-take-on-values')
    where exists (select 1 from cron.job where jobname = 'deskilo-take-on-values');
  perform cron.schedule('deskilo-take-on-values', '20 4 * * *', $job$select public.take_on_values_purge()$job$);
exception when others then
  raise notice 'pg_cron unavailable (%): an operator runs take_on_values_purge() once a day instead', sqlerrm;
end
$cron$;

-- What the files said about a customer goes with the customer, not after the days: the values and remarks of every line
-- that brought the customer or named it again, and of every line of another customer file with the same old key. A line of
-- those that nobody wrote yet is known from now on, so the rest of its file goes on. The old key and the record's id stay.
create function public.take_on_values_erase(p_workspace_id uuid, p_member uuid)
returns void language sql security definer set search_path = public as $fn$
  update public.take_on_rows r
     set data = null, remarks = null,
         verdict = case when r.record_id is null and r.refusal is null then 'known' else r.verdict end,
         record_id = case when r.refusal is null then coalesce(r.record_id, p_member) end,
         refusal = (select jsonb_object_agg(e.key, e.value) from jsonb_each(r.refusal) e where e.key in ('code', 'field', 'reason', 'line'))
    from public.take_on_batches b
   where b.id = r.batch_id and r.workspace_id = p_workspace_id
     and (r.record_id = p_member
          or (b.kind = 'customers' and r.key in (select o.key from public.take_on_rows o
                                                  where o.workspace_id = p_workspace_id and o.record_id = p_member and o.key <> '')));
$fn$;
revoke execute on function public.take_on_values_erase(uuid, uuid) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- erase_my_membership: what a file said about the person goes with the addresses
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.erase_my_membership(uuid)'::regprocedure),
    $o$  perform public.customer_addresses_erase(p_workspace_id, v_me.id);$o$,
    $n$  perform public.customer_addresses_erase(p_workspace_id, v_me.id);
  perform public.take_on_values_erase(p_workspace_id, v_me.id);$n$);
  if v_def is null then
    raise exception '1381: erase_my_membership anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- one_time_customer_release: what a file said about the customer goes with the addresses
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.one_time_customer_release(uuid, uuid)'::regprocedure),
    $o$  perform public.customer_addresses_erase(p_workspace, p_member);$o$,
    $n$  perform public.customer_addresses_erase(p_workspace, p_member);
  perform public.take_on_values_erase(p_workspace, p_member);$n$);
  if v_def is null then
    raise exception '1381: one_time_customer_release anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── where a table and a command of a business stand ──────────────────────────────────────────────────────

alter table public.command_request drop constraint command_request_command_check,
  add constraint command_request_command_check
    check (command in ('sell_credit', 'buy_package', 'submit_expense', 'distribute_expense', 'billing_customer_create',
                       'space_rental_book', 'service_charge', 'move_reservation', 'withdraw_event', 'stuck_decisions',
                       'absence_request', 'absence_withdraw', 'absence_report', 'absence_extend', 'absence_return',
                       'take_on_stage'));

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('take_on_batches', null),
('take_on_rows', null);
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1381);
