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
--   * take_on_write is the one place that calls the writers. Items and stock are answered with a refusal (DKT02) as yet.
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
  data jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object'),
  verdict text check (verdict in ('accepted', 'refused', 'known')),
  refusal jsonb check (jsonb_typeof(refusal) = 'object'),
  remarks jsonb not null default '[]'::jsonb check (jsonb_typeof(remarks) = 'array'),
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

comment on table public.take_on_batches is
  'The files a business brings from another system, each once per kind. Written by the take_on functions only.';
comment on table public.take_on_rows is
  'The lines of a file brought from another system, with the verdict on each and the record made of it. Written by the take_on functions only.';
comment on column public.take_on_rows.key is
  'The number or name of the record in the old system. For stock the JSON array [item, place], which are its key together. Empty when the line has none.';
comment on column public.take_on_rows.data is
  'The values of the line as the file has them, each a text. Emptied after take_on.keep_days.';
comment on column public.take_on_rows.refusal is
  'Why the line is refused: code, message and, where they are known, field, reason and the earlier line it repeats.';
comment on column public.take_on_rows.remarks is
  'What the line resembles: [{alike: name | email, record_id}], at most five. Never a refusal.';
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

-- Counts the lines of a file by their verdict, keeps the counts with the file and answers it as the app reads it.
create function public.take_on_answer(p_batch uuid)
returns jsonb language sql security definer set search_path = public as $fn$
  update public.take_on_batches b set counts = c.counts
    from (select jsonb_build_object('rows', count(*), 'accepted', count(*) filter (where r.verdict = 'accepted'),
                   'refused', count(*) filter (where r.verdict = 'refused'),
                   'known', count(*) filter (where r.verdict = 'known')) counts,
                 count(*) filter (where r.verdict is null) unchecked
            from public.take_on_rows r where r.batch_id = p_batch) c
   where b.id = p_batch
  returning jsonb_build_object('batch_id', b.id, 'kind', b.kind, 'file_name', b.file_name, 'state', b.state,
                               'counts', b.counts, 'left', c.unchecked);
$fn$;
revoke execute on function public.take_on_answer(uuid) from public, anon, authenticated;

-- ── a file is taken in ───────────────────────────────────────────────────────────────────────────────────

-- Refuses a file that cannot be read as one of its kind: no lines or too many, a line that is not an object of texts,
-- or columns nobody knows, all of them named at once.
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
  select jsonb_agg(k order by k collate "C") into v_unknown
    from (select distinct k from jsonb_array_elements(p_rows) e, jsonb_object_keys(e) k
           where k <> all (public.take_on_columns_v1(p_kind))) x;
  if v_unknown is not null then
    perform public.refuse('DKG11', jsonb_build_object('field', 'rows', 'reason', 'unknown_columns', 'columns', v_unknown),
      'the file has columns that are not known: ' || (select string_agg(c, ', ') from jsonb_array_elements_text(v_unknown) c));
  end if;
end;
$fn$;
revoke execute on function public.take_on_file_guard(uuid, text, jsonb) from public, anon, authenticated;

-- Writes the lines of a file. A line without a key is refused, and so is the later one of two lines that name the same
-- key, VAT number, supplier number or barcode: the refusal names the first. In a stock file, item and place are the key.
create function public.take_on_rows_store(p_batch public.take_on_batches, p_rows jsonb)
returns void language sql security definer set search_path = public as $fn$
  with entered as (
    select t.n::int line, t.e data,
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
    from judged;
$fn$;
revoke execute on function public.take_on_rows_store(public.take_on_batches, jsonb) from public, anon, authenticated;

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
  perform pg_advisory_xact_lock(hashtextextended('take_on:' || p_workspace::text, 0));
  select * into b from public.take_on_batches where workspace_id = p_workspace and kind = p_kind and sha256 = v_hash;
  if b.id is null then
    perform public.take_on_file_guard(p_workspace, p_kind, p_rows);
    insert into public.take_on_batches (workspace_id, kind, file_name, sha256)
    values (p_workspace, p_kind, v_name, v_hash) returning * into b;
    perform public.take_on_rows_store(b, p_rows);
  end if;
  perform public.command_request_end(p_workspace, p_request_id, jsonb_build_object('batch_id', b.id));
  return public.take_on_answer(b.id);
end;
$fn$;
revoke execute on function public.take_on_stage_v1(uuid, uuid, text, text, text, jsonb) from public, anon;
grant execute on function public.take_on_stage_v1(uuid, uuid, text, text, text, jsonb) to authenticated;

-- ── a line is written, or tried ──────────────────────────────────────────────────────────────────────────

-- Writes one line through the writer of its kind and answers the record's id. What the writer accepts is accepted; its
-- refusal goes up as it comes. A customer's request id is the line's own, so a line written twice is one customer.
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
    else
      perform public.refuse('DKT02', jsonb_build_object('field', 'kind', 'reason', 'not_offered', 'kind', v_kind),
        'files of this kind cannot be written yet');
  end case;
end;
$fn$;
revoke execute on function public.take_on_write(public.take_on_rows) from public, anon, authenticated;

-- Tries one line: the writer runs, and everything it did is taken back. Answers null when it went through, else the
-- refusal. A fault that says nothing about the line (a deadlock, no memory, a missing table) is no verdict and goes up.
create function public.take_on_try(p_row public.take_on_rows)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_written boolean := false;
  v_code text;
  v_message text;
  v_detail text;
begin
  begin
    perform public.take_on_write(p_row);
    -- what the tables ask at the end of a transaction is asked here: the line is taken back before that end comes
    set constraints all immediate;
    v_written := true;
    raise exception 'taken back' using errcode = 'DKI02';
  exception
    -- A state that ends in 000 stands for its whole class: every DK code, every refusal in words alone (P0), a value a
    -- column or a table does not take (22, 23), one too long for an index (54), and a right the writer asks for.
    when sqlstate 'DK000' or sqlstate 'P0000' or sqlstate '22000' or sqlstate '23000' or sqlstate '54000'
      or sqlstate '28000' or insufficient_privilege then
      -- a variable keeps its value when the block is taken back: only the raise above comes with v_written set
      if v_written then return null; end if;
      get stacked diagnostics v_code = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail;
      return public.take_on_refusal(v_code, v_message, v_detail);
  end;
end;
$fn$;
revoke execute on function public.take_on_try(public.take_on_rows) from public, anon, authenticated;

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
  b public.take_on_batches;
  v_rows uuid[];
  r public.take_on_rows;
  v_refusal jsonb;
begin
  -- held until the end: two calls at once check one part of the file after the other, never the same lines
  select * into b from public.take_on_batches where id = p_batch and workspace_id = p_workspace for update;
  if b.id is null then
    perform public.refuse('DKG11', '{"field": "batch", "reason": "unknown"}'::jsonb, 'this file is not known here');
  end if;
  perform public.take_on_guard(p_workspace, b.kind);
  select array_agg(x.id) into v_rows
    from (select id from public.take_on_rows where batch_id = b.id and verdict is null order by line limit 200) x;
  update public.take_on_rows n set verdict = 'known', record_id = k.record_id
    from (select distinct on (o.key) o.key, o.record_id
            from public.take_on_rows o join public.take_on_batches ob on ob.id = o.batch_id
           where o.workspace_id = p_workspace and o.verdict = 'accepted' and o.record_id is not null and o.batch_id <> b.id
             and ob.kind = b.kind and ob.state <> 'undone'
             and o.key in (select w.key from public.take_on_rows w where w.id = any (v_rows))
           order by o.key, o.applied_at desc nulls last, o.id) k
   where n.id = any (v_rows) and n.key = k.key;
  perform public.take_on_remark(p_workspace, b.kind, v_rows);
  for r in select * from public.take_on_rows where id = any (v_rows) and verdict is null order by line loop
    v_refusal := public.take_on_try(r);
    update public.take_on_rows set verdict = case when v_refusal is null then 'accepted' else 'refused' end, refusal = v_refusal
     where id = r.id;
  end loop;
  return public.take_on_answer(b.id);
end;
$fn$;
revoke execute on function public.take_on_check_v1(uuid, uuid) from public, anon;
grant execute on function public.take_on_check_v1(uuid, uuid) to authenticated;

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

select public.set_deskilo_schema_version(1380);
