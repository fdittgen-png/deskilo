-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table; two new functions the app calls; one optional key, charge, in a line and one, charges_declined, in the header
--  of a quote or an order. No signature changes. An app of the last release saves and reads as before while the feature is
--  off, and it is off until a business switches it on; with it on, the lines it sends back without the key stay the charges
--  they are.)
--
-- Freight, packing and handling on a quote and an order, with the right VAT.
--
--   * charge_codes: the charges a business makes, each with its words, how it is taxed (at the rates of the lines it goes with,
--     or at a rate of its own), whether every delivered order gets one, its amount before VAT and the net of the goods from
--     which it is free. A code is switched off, never deleted. charge_codes_v1 lists them, save_charge_code_v1 makes or
--     edits one.
--   * A charge is a line like any other, with the key charge {code, auto, group}: one unit of a general supply, of no item
--     and no service, never delivered and never priced from a list. So it is numbered, taxed, totalled, frozen and
--     invoiced by what does that for every line.
--   * The server works the charges out each time a draft is saved, after the lines are priced (document_charges_set). A
--     confirmed revision is never touched.
--   * A charge that comes by itself and was deleted stays away while its code stands in the header's charges_declined.
--   * The policy delivery_charges, stored since the customer groups and without effect until now, decides: no charge is made
--     under a stop, and a typed one is refused.
-- Who may: a code, whoever changes the business's settings; reading them also whoever issues invoices or reads the finances;
-- a charge, whoever saves the quote or the order.
-- Refusals: DKQ17 a typed charge that may not be (detail line_<n>_charge:<source>, the source line, order, customer, group,
-- workspace, default or feature, several separated by commas); DKQ06 line_<n>_charge a charge of a wrong shape or an unknown code,
-- line_<n>_quantity, _base_quantity, _supply, _item and _service a charge that is not one unit of a general supply,
-- charges_declined, lines_too_many when the charges would make more than 100 lines, and for a code the name of the field,
-- code_taken or code_fixed; DKQ01 no such code; DKQ02 the code changed since it was read; DKN01 not allowed, or switched off.

-- ── the codes ───────────────────────────────────────────────────────────────────────────────────────────────────────
create table public.charge_codes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  code text not null check (code = btrim(code) and char_length(code) between 1 and 20),
  label text not null check (label = btrim(label) and char_length(label) between 1 and 80),
  vat_mode text not null default 'follow' check (vat_mode in ('follow', 'own_rate')),
  vat_rate_id uuid references public.vat_rates (id),
  auto text not null default 'none' check (auto in ('none', 'per_order')),
  amount_minor bigint check (amount_minor between 1 and 2000000000),
  free_from_minor bigint check (free_from_minor between 1 and 2000000000),
  active boolean not null default true,
  revision integer not null default 1 check (revision >= 1),
  constraint charge_codes_own_rate check ((vat_mode = 'own_rate') = (vat_rate_id is not null)),
  constraint charge_codes_auto_amount check (auto = 'none' or amount_minor is not null)
);
select public.ensure_system_columns('charge_codes');
select public.ensure_table_guards('public.charge_codes', array['workspaceSettings', 'issueInvoices', 'viewFinances']);
create unique index charge_codes_code on public.charge_codes (workspace_id, lower(code));
create trigger vat_rate_in_business before insert or update of vat_rate_id, workspace_id on public.charge_codes
  for each row execute function public.vat_rate_in_business('vat_rate_id', 'workspace_id');
comment on table public.charge_codes is
  'The charges a business adds to its quotes and orders: freight, packing, handling.';
comment on column public.charge_codes.vat_mode is
  'follow: the charge takes the rates of the lines it goes with; own_rate: the rate of vat_rate_id.';
comment on column public.charge_codes.auto is
  'per_order: one charge on every quote and order that is delivered; none: only where somebody types it.';
comment on column public.charge_codes.amount_minor is
  'The amount before VAT, in the minor units of the business''s currency.';
comment on column public.charge_codes.free_from_minor is
  'The net of the goods from which the automatic charge is not made; empty: it is always made.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('charge_codes', null);
-- END EXPORT TABLE ROWS

-- The code [c] as its command and its list answer it.
create or replace function public.charge_code_json(c public.charge_codes)
returns jsonb
language sql immutable set search_path = public as $fn$
  select jsonb_build_object('id', c.id, 'code', c.code, 'label', c.label, 'vat_mode', c.vat_mode, 'vat_rate_id', c.vat_rate_id,
                            'auto', c.auto, 'amount_minor', c.amount_minor, 'free_from_minor', c.free_from_minor,
                            'active', c.active, 'revision', c.revision);
$fn$;
revoke execute on function public.charge_code_json(public.charge_codes) from public, anon, authenticated;

-- Every charge code of [p_workspace_id], the active ones first, then by name. Read by whoever writes or reads its quotes
-- and orders, or changes its settings (DKN01).
create or replace function public.charge_codes_v1(p_workspace_id uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  -- any one of the three rights opens the list
  perform public.command_actor(p_workspace_id,
            case when public.has_permission(p_workspace_id, 'issueInvoices') then 'issueInvoices'
                 when public.has_permission(p_workspace_id, 'viewFinances') then 'viewFinances'
                 else 'workspaceSettings' end,
            'deliveryCharges', 'not allowed to read the charge codes', 'the delivery charges are off');
  return coalesce((select jsonb_agg(public.charge_code_json(c) order by not c.active, lower(c.label), lower(c.code))
                     from public.charge_codes c where c.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.charge_codes_v1(uuid) from public, anon;
grant execute on function public.charge_codes_v1(uuid) to authenticated;

-- Makes a charge code of [p_workspace_id], or edits the one [p_code] names by its id at the revision it was read. The code
-- is sent whole: a field left out is empty. Its word never changes once it is there: documents and what they
-- declined name it. Once per [p_request_id]: the same request again answers the code it saved.
create or replace function public.save_charge_code_v1(p_workspace_id uuid, p_request_id uuid, p_code jsonb)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_whole constant text := '^[1-9][0-9]{0,9}$';
  v_key text;
  v_wrong text;
  v_id text := p_code ->> 'id';
  v_code text := btrim(coalesce(p_code ->> 'code', ''));
  v_label text := btrim(coalesce(p_code ->> 'label', ''));
  v_mode text := coalesce(p_code ->> 'vat_mode', 'follow');
  v_rate text := nullif(p_code ->> 'vat_rate_id', '');
  v_auto text := coalesce(p_code ->> 'auto', 'none');
  v_amount text := p_code ->> 'amount_minor';
  v_free text := p_code ->> 'free_from_minor';
  v_digest text;
  v_done jsonb;
  v_row public.charge_codes;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'deliveryCharges',
                               'not allowed to maintain the charge codes', 'the delivery charges are off');
  if p_code is null or jsonb_typeof(p_code) <> 'object' then
    raise exception 'a charge code is an object of named fields' using errcode = 'DKQ06', detail = 'charge_code';
  end if;
  for v_key in select jsonb_object_keys(p_code) loop
    if v_key not in ('id', 'revision', 'code', 'label', 'vat_mode', 'vat_rate_id', 'auto', 'amount_minor',
                     'free_from_minor', 'active') then
      raise exception 'a charge code has no such field' using errcode = 'DKQ06', detail = v_key;
    end if;
  end loop;
  v_digest := md5(p_workspace_id::text || '|' || p_code::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'charge_code_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if v_id is not null then
    -- a text that is no id names no code of the business
    if v_id ~ v_uuid then
      select * into v_row from public.charge_codes c where c.id = v_id::uuid and c.workspace_id = p_workspace_id for update;
    end if;
    if v_row.id is null then raise exception 'unknown charge code' using errcode = 'DKQ01'; end if;
    if v_row.revision::text is distinct from (p_code ->> 'revision') then
      raise exception 'the charge code changed since it was read' using errcode = 'DKQ02', detail = v_row.revision::text;
    end if;
  end if;
  v_wrong := case
    when char_length(v_code) not between 1 and 20 then 'code'
    when v_row.id is not null and v_code <> v_row.code then 'code_fixed'
    when char_length(v_label) not between 1 and 80 then 'label'
    when v_mode not in ('follow', 'own_rate') then 'vat_mode'
    when (v_mode = 'own_rate') <> (v_rate is not null) then 'vat_rate_id'
    when v_rate !~ v_uuid then 'vat_rate_id'
    when v_auto not in ('none', 'per_order') then 'auto'
    when v_amount !~ v_whole or (v_amount is null and v_auto = 'per_order') then 'amount_minor'
    when v_free !~ v_whole then 'free_from_minor'
    when coalesce(jsonb_typeof(p_code -> 'active'), 'boolean') <> 'boolean' then 'active' end;
  -- the two amounts are read as numbers only once they are known to be whole ones
  if v_wrong is null then
    v_wrong := case when v_amount::bigint > 2000000000 then 'amount_minor'
                    when v_free::bigint > 2000000000 then 'free_from_minor' end;
  end if;
  -- the rate a code has may stay after it was switched off; another one is an active rate of the business
  if v_wrong is null and v_rate is not null and v_rate::uuid is distinct from v_row.vat_rate_id
     and not exists (select 1 from public.vat_rates r where r.id = v_rate::uuid and r.workspace_id = p_workspace_id and r.active) then
    v_wrong := 'vat_rate_id';
  end if;
  if v_wrong is not null then
    raise exception 'the charge code is not complete' using errcode = 'DKQ06', detail = v_wrong;
  end if;
  -- the unique index decides, so two codes made at the same moment cannot both have the word
  begin
    if v_row.id is null then
      insert into public.charge_codes (workspace_id, code, label, vat_mode, vat_rate_id, auto, amount_minor, free_from_minor, active)
      values (p_workspace_id, v_code, v_label, v_mode, v_rate::uuid, v_auto, v_amount::bigint, v_free::bigint,
              coalesce((p_code ->> 'active')::boolean, true))
      returning * into v_row;
    else
      update public.charge_codes
         set label = v_label, vat_mode = v_mode, vat_rate_id = v_rate::uuid, auto = v_auto, amount_minor = v_amount::bigint,
             free_from_minor = v_free::bigint, active = coalesce((p_code ->> 'active')::boolean, true), revision = revision + 1
       where id = v_row.id
      returning * into v_row;
    end if;
  exception when unique_violation then
    raise exception 'another charge has this code' using errcode = 'DKQ06', detail = 'code_taken';
  end;
  return public.request_finish(p_workspace_id, p_request_id, 'charge_code_save', v_digest, public.charge_code_json(v_row));
end;
$fn$;
revoke execute on function public.save_charge_code_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.save_charge_code_v1(uuid, uuid, jsonb) to authenticated;

-- ── a charge as a line ──────────────────────────────────────────────────────────────────────────────────────────────
-- Whether [p_charge], the key charge of a line, has the known keys and each of its shape. Which codes there are is read when
-- the draft is saved.
create or replace function public.document_charge_valid(p_charge jsonb)
returns boolean
language sql immutable set search_path = public as $fn$
  select case when jsonb_typeof(p_charge) is distinct from 'object' then false
    else p_charge - 'code' - 'auto' - 'group' = '{}'::jsonb
     and jsonb_typeof(p_charge -> 'code') is not distinct from 'string'
     and char_length(btrim(p_charge ->> 'code')) between 1 and 20
     and coalesce(jsonb_typeof(p_charge -> 'auto'), 'null') in ('null', 'boolean')
     and coalesce(p_charge ->> 'group' ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$', true) end;
$fn$;
revoke execute on function public.document_charge_valid(jsonb) from public, anon, authenticated;

-- The header [p_header] with its key charges_declined, the codes of the automatic charges the document does without, as a
-- list of codes named once each. An empty list says the same as none, so it is stored as none. DKQ06 for anything else.
create or replace function public.document_charges_declined_clean(p_header jsonb)
returns jsonb
language plpgsql immutable set search_path = public as $fn$
declare
  v_sent jsonb := nullif(p_header -> 'charges_declined', 'null'::jsonb);
  v_ok boolean;
begin
  if v_sent is null then return p_header; end if;
  v_ok := jsonb_typeof(v_sent) = 'array';
  if v_ok then
    v_ok := jsonb_array_length(v_sent) <= 100
            and not exists (select 1 from jsonb_array_elements(v_sent) e
                             where jsonb_typeof(e) <> 'string' or char_length(btrim(e #>> '{}')) not between 1 and 20);
  end if;
  if not v_ok then
    raise exception 'the charges a document does without are a list of their codes' using errcode = 'DKQ06',
      detail = 'charges_declined';
  end if;
  return p_header || jsonb_build_object('charges_declined',
    (select jsonb_agg(distinct btrim(e)) from jsonb_array_elements_text(v_sent) e));
end;
$fn$;
revoke execute on function public.document_charges_declined_clean(jsonb) from public, anon, authenticated;

-- ── what a charge goes with ─────────────────────────────────────────────────────────────────────────────────────────
-- The lines [p_lines] of a draft that are no charges, numbered, as a charge reads them: whether a line is goods, whether
-- its own word stops the charges, the VAT rate it will be issued with and that rate's percentage on [p_on], and its net.
-- The net is worked out by the function the issuer works it out with, with the percentage the issuer takes for this
-- customer: a price with VAT in it is another net when the invoice bears none. A line that cannot be worked out yet has
-- a net of 0.
create or replace function public.document_charge_base(
  p_workspace_id uuid, p_member_id uuid, p_lines jsonb, p_currency text, p_on date)
returns table (line_no integer, goods boolean, stopped boolean, vat_rate_id uuid, percent numeric, net bigint)
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_ws public.workspaces;
  v_regime text;
  v_buyer jsonb := public.standalone_invoice_buyer(p_workspace_id, p_member_id);
  v_day date := least(p_on, public.workspace_today(p_workspace_id));
  v_default uuid;
  v_line jsonb;
  v_item uuid;
  v_general text;
  v_property text;
begin
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(v_ws.vat_regime, 'not_subject');
  -- a category the customer or the place gives leaves no percentage; goods are asked for as a general supply, as the
  -- issuer asks for them
  select max(c.category) filter (where c.supply = 'general'), max(c.category) filter (where c.supply = 'property')
    into v_general, v_property
    from (select s.supply, public.supply_vat_category_for(p_workspace_id, v_day, coalesce(v_buyer ->> 'vat_treatment', 'auto'),
                   s.supply, v_regime, public.member_issuer_country(p_workspace_id, p_member_id),
                   coalesce(nullif(v_buyer ->> 'country', ''), v_ws.country_code),
                   coalesce(public.invoice_legal_snapshot(p_workspace_id, p_member_id, '{}'::jsonb) ->> 'buyer_capacity', 'unknown'),
                   coalesce((v_ws.invoice_legal ->> 'reverse_charge')::boolean, true)) as category
            from (values ('general'), ('property')) s (supply)) c;
  select r.id into v_default from public.vat_rates r
   where r.workspace_id = p_workspace_id and r.is_default and r.active order by r.valid_from desc limit 1;
  for v_line in select e from jsonb_array_elements(p_lines) e where not e ? 'charge' loop
    line_no := (v_line ->> 'line_no')::integer;
    goods := v_line ->> 'supply' = 'goods';
    stopped := coalesce((v_line #>> '{policies,delivery_charges}')::boolean, true) is false;
    vat_rate_id := null;
    if v_regime <> 'not_subject' then
      -- goods without a rate of their own are issued with their item's, anything else with the business's default
      v_item := case when goods then (v_line ->> 'item_id')::uuid end;
      select r.id into vat_rate_id from public.vat_rates r
       where r.workspace_id = p_workspace_id
         and r.id = coalesce((v_line ->> 'vat_rate_id')::uuid,
                             (select s.vat_rate_id from public.services s where s.id = v_item and s.workspace_id = p_workspace_id),
                             case when v_item is not null then public.item_rate_in_force(p_workspace_id, v_item, 'vat_rate_id') end,
                             v_default);
    end if;
    percent := coalesce(public.vat_rate_percent_at(vat_rate_id, v_day), 0);
    -- the words and the unit of a line change nothing about its amount, so a draft without them still has a net
    net := coalesce((public.standalone_invoice_line_v1(
             v_line || '{"description": "-", "supply": "general", "unit": {"code": "-", "label": "-"}}'::jsonb, 1, p_currency,
             case when case when v_line ->> 'supply' = 'property' then v_property else v_general end <> '' then 0
                  else percent end, '', v_day)
             #>> '{line,commercial,amounts,net_minor}')::bigint, 0);
    return next;
  end loop;
end;
$fn$;
revoke execute on function public.document_charge_base(uuid, uuid, jsonb, text, date) from public, anon, authenticated;

-- Shares [p_total] minor units among [p_shares] ({vat_rate_id, line_no, net}, one per rate) by their net: whole units each,
-- and the units left to the largest share, of equal ones to the one with the lowest line. A share that gets nothing is
-- left out. Without a total (an amount nobody typed yet) the largest share alone answers, with no units.
create or replace function public.document_charge_split(p_total bigint, p_shares jsonb)
returns table (vat_rate_id uuid, units bigint)
language sql immutable set search_path = public as $fn$
  with share as (
    select (s ->> 'vat_rate_id')::uuid as rate, (s ->> 'line_no')::integer as line_no, (s ->> 'net')::numeric as net,
           row_number() over (order by (s ->> 'net')::numeric desc, (s ->> 'line_no')::integer) as rank,
           sum((s ->> 'net')::numeric) over () as whole
      from jsonb_array_elements(p_shares) s),
  -- div and not a division: a quotient rounded up to the next unit would give away one unit too many
  part as (select *, case when whole > 0 then div(p_total * net, whole) else 0 end as units from share)
  select p.rate, (p.units + case when p.rank = 1 then p_total - sum(p.units) over () else 0 end)::bigint
    from part p
   where p.rank = 1 or (p_total is not null and p.units > 0)
   order by p.line_no;
$fn$;
revoke execute on function public.document_charge_split(bigint, jsonb) from public, anon, authenticated;

-- The lines of one charge: one per part of [p_total] over [p_shares], all in the group and of the code of [p_charge] (the
-- key as each line states it). [p_first] is what every line says besides (words, unit, basis); [p_have] are the lines the
-- charge had, and a part takes over the identity, the number and the origin of the one of its rate, else of one no part
-- of its rate took, so an order still knows the line of its quote. A number or an identity in [p_taken] is another line's.
create or replace function public.document_charge_lines(
  p_first jsonb, p_charge jsonb, p_total bigint, p_shares jsonb, p_digits integer, p_have jsonb, p_taken jsonb)
returns jsonb
language plpgsql stable set search_path = public as $fn$
declare
  v_out jsonb := '[]'::jsonb;
  v_left jsonb := p_have;
  v_parts jsonb;
  v_part jsonb;
  v_at integer;
  v_own jsonb;
begin
  select jsonb_agg(jsonb_build_object('rate', s.vat_rate_id, 'units', s.units, 'had', exists (
           select 1 from jsonb_array_elements(p_have) h where h ->> 'vat_rate_id' is not distinct from s.vat_rate_id::text)))
    into v_parts from public.document_charge_split(p_total, p_shares) s;
  for v_part in select e from jsonb_array_elements(v_parts) e loop
    select min(i)::integer - 1 into v_at from jsonb_array_elements(v_left) with ordinality t(h, i)
     where case when (v_part ->> 'had')::boolean then h ->> 'vat_rate_id' is not distinct from v_part ->> 'rate'
                else not exists (select 1 from jsonb_array_elements(v_parts) o where o ->> 'rate' is not distinct from h ->> 'vat_rate_id') end;
    v_own := coalesce(v_left -> v_at, '{}'::jsonb);
    if v_at is not null then v_left := v_left - v_at; end if;
    if p_taken @> jsonb_build_array(v_own ->> 'line_id') then v_own := '{}'::jsonb; end if;
    if v_own ->> 'line_no' ~ '^[0-9]{1,4}$' then
      if p_taken @> jsonb_build_array((v_own ->> 'line_no')::integer) then v_own := v_own - 'line_no'; end if;
    end if;
    v_out := v_out || jsonb_build_array(p_first || jsonb_strip_nulls(jsonb_build_object(
      'line_id', coalesce(v_own ->> 'line_id', gen_random_uuid()::text), 'line_no', v_own -> 'line_no', 'origin', v_own -> 'origin',
      'vat_rate_id', v_part -> 'rate', 'charge', p_charge,
      'unit_price', case when p_total is not null
                         then trim_scale(((v_part ->> 'units')::numeric / 10::numeric ^ p_digits))::text end)));
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.document_charge_lines(jsonb, jsonb, bigint, jsonb, integer, jsonb, jsonb)
  from public, anon, authenticated;

-- ── the charges of a draft ──────────────────────────────────────────────────────────────────────────────────────────
-- The lines [p_lines] of a quote or an order being saved, cleaned and priced and still in the order they were sent
-- ([p_sent]), with the charges the document has:
--   * an automatic charge that was sent is dropped, and those that apply are made anew at the end: one per active code that
--     comes by itself, when the goods are delivered, the policy allows, the header does not decline the code and the net of
--     the goods is below the amount it is free from;
--   * a typed charge keeps its amount and its place; one that follows is split over the rates of the lines it goes with.
-- A charge goes with the goods lines, less those whose own word stops the charges; a document without goods has no automatic
-- charge, and a typed one goes with all its other lines. A line that does not say whether it is a charge is what the draft
-- stores it as, so an app that does not know the key neither loses a charge nor doubles it.
-- [p_header] is the header as it will be stored, [p_order_type] an order's kind (null for a quote). With the feature off no
-- code is read. DKQ17 a typed charge that may not be, and what says so; DKQ06 a code the business does not have, parts of
-- one charge that disagree, more lines than a document has.
create or replace function public.document_charges_set(
  p_workspace_id uuid, p_member_id uuid, p_sent jsonb, p_lines jsonb, p_stored jsonb, p_header jsonb, p_on date, p_currency text,
  p_order_type text)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_stored constant jsonb := case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end;
  v_on constant boolean := public.feature_effective(p_workspace_id, 'deliveryCharges') is true;
  v_currency text;
  v_own_currency text;
  v_digits integer;
  v_kept jsonb := '[]'::jsonb;   -- the lines without the automatic charges, each with its place in what was sent
  v_line jsonb;
  v_idx bigint;
  v_had jsonb;
  v_check jsonb;
  v_typed text[] := '{}';
  v_plain jsonb;
  v_numbered jsonb;
  v_allowed boolean;
  v_source text;
  v_goods boolean;
  v_shares jsonb;
  v_net bigint;
  v_taken jsonb;
  v_code public.charge_codes;
  v_group text;
  v_groups text[] := '{}';
  v_parts jsonb;
  v_total bigint;
  v_out jsonb := '[]'::jsonb;
begin
  for v_line, v_idx in select e, i from jsonb_array_elements(p_lines) with ordinality t(e, i) loop
    if not v_line ? 'charge' and (p_sent -> (v_idx::integer - 1)) ? 'charge' is not true then
      v_had := null;
      select s -> 'charge' into v_had from jsonb_array_elements(v_stored) s where s ->> 'line_id' = v_line ->> 'line_id' and s ? 'charge' limit 1;
      if v_had is not null then
        v_line := v_line || jsonb_build_object('charge', v_had);
        -- a charge stays one unit of no item, also where the app that sent it does not know it is one
        if (v_had ->> 'auto')::boolean is not true then
          v_check := public.customer_quote_line_clean(v_line, v_idx::integer) -> 'missing';
          if jsonb_array_length(v_check) > 0 then
            raise exception 'a charge is one unit of its own amount' using errcode = 'DKQ06',
              detail = (select string_agg(m, ',') from jsonb_array_elements_text(v_check) m);
          end if;
        end if;
      end if;
    end if;
    continue when (v_line #>> '{charge,auto}')::boolean;
    if v_line ? 'charge' then v_typed := v_typed || ('line_' || v_idx || '_charge'); end if;
    v_kept := v_kept || jsonb_build_array(jsonb_build_object('line', v_line, 'pos', v_idx));
  end loop;
  v_plain := (select coalesce(jsonb_agg(k -> 'line' order by i), '[]'::jsonb) from jsonb_array_elements(v_kept) with ordinality t(k, i)
               where not (k -> 'line') ? 'charge');
  if not v_on then
    if cardinality(v_typed) > 0 then
      raise exception 'delivery charges are not switched on in this business' using errcode = 'DKQ17',
        detail = array_to_string(v_typed, ':feature,') || ':feature';
    end if;
    return v_plain;
  end if;
  -- goods that come back bring no charge; a typed one is refused by the rule of the return, which knows its own lines
  if p_order_type = 'return' then
    return (select coalesce(jsonb_agg(k -> 'line' order by i), '[]'::jsonb) from jsonb_array_elements(v_kept) with ordinality t(k, i));
  end if;
  if cardinality(v_typed) = 0
     and (p_header ->> 'delivery_mode' is distinct from 'delivered'
          or not exists (select 1 from public.charge_codes c where c.workspace_id = p_workspace_id and c.active and c.auto = 'per_order')) then
    return v_plain;
  end if;

  select w.currency_code into v_own_currency from public.workspaces w where w.id = p_workspace_id;
  v_currency := coalesce(p_currency, v_own_currency);
  v_digits := public.currency_minor_digits(v_currency);
  -- numbered over everything that was sent, so a number typed twice is named by its place there
  v_numbered := public.document_lines_numbered(p_workspace_id, p_lines);
  v_goods := exists (select 1 from jsonb_array_elements(v_plain) e where e ->> 'supply' = 'goods');
  -- one share per percentage: two rates of one percentage are one rate to whoever reads the document
  with base as (
    select b.* from public.document_charge_base(p_workspace_id, p_member_id,
      (select coalesce(jsonb_agg(n), '[]'::jsonb) from jsonb_array_elements(v_numbered) n
        where exists (select 1 from jsonb_array_elements(v_plain) e where e ->> 'line_id' = n ->> 'line_id')), v_currency, p_on) b
     where not b.stopped and (b.goods or not v_goods)),
  share as (
    select (array_agg(b.vat_rate_id order by b.line_no))[1] as rate, min(b.line_no) as line_no, sum(b.net) as net
      from base b group by b.percent)
  select coalesce(jsonb_agg(jsonb_build_object('vat_rate_id', s.rate, 'line_no', s.line_no, 'net', s.net)), '[]'::jsonb),
         coalesce(sum(s.net), 0)
    into v_shares, v_net from share s;
  select e.allowed, e.source into v_allowed, v_source
    from public.sales_policy_effective(p_workspace_id, 'delivery_charges', p_member_id, p_header -> 'policies', null) e;
  -- every line a charge could go with says no for itself
  if v_allowed and v_shares = '[]'::jsonb and v_plain <> '[]'::jsonb then
    v_allowed := false;
    v_source := 'line';
  end if;
  if not v_allowed and cardinality(v_typed) > 0 then
    raise exception 'charges are stopped here' using errcode = 'DKQ17',
      detail = array_to_string(v_typed, ':' || v_source || ',') || ':' || v_source;
  end if;
  -- a document of nothing but charges: they take the rate every line without one takes
  if v_shares = '[]'::jsonb then v_shares := '[{"line_no": 0, "net": 0}]'::jsonb; end if;

  for v_line, v_idx in select k -> 'line', (k ->> 'pos')::bigint from jsonb_array_elements(v_kept) with ordinality t(k, i) order by i loop
    if not v_line ? 'charge' then
      v_out := v_out || jsonb_build_array(v_line);
      continue;
    end if;
    v_group := v_line #>> '{charge,group}';
    continue when v_group = any (v_groups);
    v_groups := v_groups || v_group;
    -- the parts of one charge are one amount, and a code switched off since stays on the draft that has it
    select jsonb_agg(k -> 'line' order by i) into v_parts from jsonb_array_elements(v_kept) with ordinality t(k, i)
     where k #>> '{line,charge,group}' = v_group;
    v_code := null;
    select * into v_code from public.charge_codes c
     where c.workspace_id = p_workspace_id and lower(c.code) = lower(v_line #>> '{charge,code}')
       and (c.active or exists (select 1 from jsonb_array_elements(v_stored) s where lower(s #>> '{charge,code}') = lower(c.code)));
    if v_code.id is null or exists (select 1 from jsonb_array_elements(v_parts) p
                                     where lower(p #>> '{charge,code}') <> lower(v_code.code) or p ->> 'basis' <> v_line ->> 'basis') then
      raise exception 'a charge names a code of the business, the same on each of its parts' using errcode = 'DKQ06',
        detail = 'line_' || v_idx || '_charge';
    end if;
    if exists (select 1 from jsonb_array_elements(v_parts) p where p ->> 'unit_price' is null) then
      -- an amount nobody typed is not split
      v_total := null;
      v_line := v_line - 'unit_price';
    else
      v_total := (select round(sum((p ->> 'unit_price')::numeric) * 10::numeric ^ v_digits) from jsonb_array_elements(v_parts) p);
    end if;
    v_out := v_out || public.document_charge_lines(
      jsonb_build_object('description', v_code.label, 'unit', '{"code": "flat", "label": "flat", "un_ece_code": "LS"}'::jsonb)
        || (v_line - 'line_id' - 'line_no' - 'origin' - 'vat_rate_id' - 'charge' - 'requested_on' - 'delivery_address' - 'policies'),
      jsonb_build_object('code', v_code.code, 'auto', false, 'group', v_group), v_total,
      case when v_code.vat_mode = 'own_rate' then jsonb_build_array(jsonb_build_object('vat_rate_id', v_code.vat_rate_id, 'line_no', 0, 'net', 0))
           else v_shares end, v_digits, v_parts, '[]'::jsonb);
  end loop;

  -- an amount is configured in the business's currency: a draft in another one gets none, as it gets no configured price
  if v_allowed and v_goods and p_header ->> 'delivery_mode' = 'delivered' and v_currency = v_own_currency then
    v_taken := (select coalesce(jsonb_agg(e -> 'line_id'), '[]'::jsonb)
                       || coalesce(jsonb_agg((e ->> 'line_no')::integer) filter (where e ->> 'line_no' is not null), '[]'::jsonb)
                  from jsonb_array_elements(v_out) e);
    for v_code in select * from public.charge_codes c
                   where c.workspace_id = p_workspace_id and c.active and c.auto = 'per_order'
                     and (c.free_from_minor is null or v_net < c.free_from_minor)
                     and not exists (select 1 from jsonb_array_elements_text(coalesce(p_header -> 'charges_declined', '[]'::jsonb)) d
                                      where lower(d) = lower(c.code))
                   order by lower(c.code) loop
      select coalesce(jsonb_agg(s order by i), '[]'::jsonb) into v_parts from jsonb_array_elements(v_stored) with ordinality t(s, i)
       where (s #>> '{charge,auto}')::boolean and lower(s #>> '{charge,code}') = lower(v_code.code);
      v_out := v_out || public.document_charge_lines(
        jsonb_build_object('description', v_code.label, 'quantity', '1', 'basis', 'net', 'base_quantity', '1', 'supply', 'general',
                           'price_source', 'none', 'unit', '{"code": "flat", "label": "flat", "un_ece_code": "LS"}'::jsonb),
        jsonb_build_object('code', v_code.code, 'auto', true, 'group', coalesce(v_parts #>> '{0,charge,group}', gen_random_uuid()::text)),
        v_code.amount_minor,
        case when v_code.vat_mode = 'own_rate' then jsonb_build_array(jsonb_build_object('vat_rate_id', v_code.vat_rate_id, 'line_no', 0, 'net', 0))
             else v_shares end, v_digits, v_parts, v_taken);
    end loop;
  end if;
  if jsonb_array_length(v_out) > 100 then
    raise exception 'a document has at most 100 lines, its charges included' using errcode = 'DKQ06', detail = 'lines_too_many';
  end if;
  return v_out;
end;
$fn$;
revoke execute on function public.document_charges_set(uuid, uuid, jsonb, jsonb, jsonb, jsonb, date, text, text)
  from public, anon, authenticated;

-- ── the business's own word on the charges may be changed now that something reads it ───────────────────────────────
update public.setting_definitions
   set editable = true, note = 'Whether an order is charged for its delivery. Off: no delivery charge is added and none may be typed, unless the group, the customer or the order says otherwise.'
 where key = 'sales.delivery_charges';

-- ── the cleaners, the saves and the order of a quote ────────────────────────────────────────────────────────────────
-- the key charge of a line
-- restates 1347: 17 of 113 lines change
CREATE OR REPLACE FUNCTION public.customer_quote_line_clean(p_line jsonb, p_index integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_missing text[] := '{}';
  v_pre text := 'line_' || p_index || '_';
  v_dec constant text := '^[0-9]{1,12}(\.[0-9]{1,6})?$';
  v_desc text := btrim(coalesce(p_line ->> 'description', ''));
  v_qty text := btrim(coalesce(p_line ->> 'quantity', ''));
  v_price text := btrim(coalesce(p_line ->> 'unit_price', ''));
  v_base text := btrim(coalesce(nullif(p_line ->> 'base_quantity', ''), '1'));
  v_basis text := coalesce(nullif(p_line ->> 'basis', ''), 'net');
  v_supply text := coalesce(p_line ->> 'supply', '');
  v_unit jsonb := coalesce(nullif(p_line -> 'unit', 'null'::jsonb), '{}'::jsonb);
  v_no_unit boolean;
  v_line_id uuid;
  v_rate uuid;
  v_service uuid;
  v_charge jsonb := nullif(p_line -> 'charge', 'null'::jsonb);
begin
  if p_line is null or jsonb_typeof(p_line) <> 'object' then
    return jsonb_build_object('line', null, 'missing', to_jsonb(array[v_pre || 'shape']));
  end if;
  -- a charge is one unit of a general supply, of no item and no service: one that says no quantity has that one
  if v_charge is not null then
    if v_qty = '' then v_qty := '1'; end if;
    if not public.document_charge_valid(v_charge) then v_missing := v_missing || (v_pre || 'charge'); end if;
    if v_qty ~ v_dec and v_qty::numeric <> 1 then v_missing := v_missing || (v_pre || 'quantity'); end if;
    if v_base ~ v_dec and v_base::numeric > 0 and v_base::numeric <> 1 then v_missing := v_missing || (v_pre || 'base_quantity'); end if;
    if v_supply in ('property', 'goods') then v_missing := v_missing || (v_pre || 'supply'); end if;
    if coalesce(p_line ->> 'item_id', '') <> '' or coalesce(p_line ->> 'variant_id', '') <> '' then
      v_missing := v_missing || (v_pre || 'item');
    end if;
    if coalesce(p_line ->> 'service_id', '') <> '' then v_missing := v_missing || (v_pre || 'service'); end if;
  end if;
  -- what is left out is no fault here: it is kept as absent, and document_lines_missing names it
  if char_length(v_desc) > 300 then v_missing := v_missing || (v_pre || 'description'); end if;
  if v_qty <> '' and (v_qty !~ v_dec or v_qty::numeric <= 0) then v_missing := v_missing || (v_pre || 'quantity'); end if;
  if v_price <> '' and v_price !~ v_dec then v_missing := v_missing || (v_pre || 'unit_price'); end if;
  if v_base !~ v_dec or v_base::numeric <= 0 then v_missing := v_missing || (v_pre || 'base_quantity'); end if;
  if v_basis not in ('net', 'gross') then v_missing := v_missing || (v_pre || 'basis'); end if;
  if v_supply not in ('general', 'property', 'goods') then v_missing := v_missing || (v_pre || 'supply'); end if;
  -- a goods line may wait for its stock item; what is on hand is read when it is invoiced
  if v_supply = 'goods' and nullif(p_line ->> 'item_id', '') is not null and (p_line ->> 'item_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    v_missing := v_missing || (v_pre || 'item');
  end if;
  if v_supply = 'goods' and nullif(p_line ->> 'variant_id', '') is not null
     and (p_line ->> 'variant_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    v_missing := v_missing || (v_pre || 'variant');
  end if;
  -- a unit is whole or left out; half of one is typed wrong
  v_no_unit := jsonb_typeof(v_unit) = 'object' and btrim(coalesce(v_unit ->> 'code', '')) = ''
               and btrim(coalesce(v_unit ->> 'label', '')) = '';
  if not v_no_unit and (btrim(coalesce(v_unit ->> 'code', '')) = '' or char_length(v_unit ->> 'code') > 20
     or btrim(coalesce(v_unit ->> 'label', '')) = '' or char_length(v_unit ->> 'label') > 20
     or (coalesce(v_unit ->> 'un_ece_code', '') <> '' and (v_unit ->> 'un_ece_code') !~ '^[A-Z0-9]{2,3}$')) then
    v_missing := v_missing || (v_pre || 'unit');
  end if;
  if p_line ->> 'line_id' is null then v_line_id := gen_random_uuid();
  elsif (p_line ->> 'line_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then v_line_id := (p_line ->> 'line_id')::uuid;
  else v_line_id := null; v_missing := v_missing || (v_pre || 'line_id'); end if;
  if nullif(p_line ->> 'vat_rate_id', '') is null then v_rate := null;
  elsif (p_line ->> 'vat_rate_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then v_rate := (p_line ->> 'vat_rate_id')::uuid;
  else v_missing := v_missing || (v_pre || 'vat_rate'); end if;
  -- #4510: a line may name the catalogue service it was picked from (its own, never goods); the business's catalogue is read when the draft is saved
  if nullif(p_line ->> 'service_id', '') is null then v_service := null;
  elsif (p_line ->> 'service_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then v_service := (p_line ->> 'service_id')::uuid;
  else v_missing := v_missing || (v_pre || 'service'); end if;
  if v_service is not null and v_supply = 'goods' then v_missing := v_missing || (v_pre || 'service'); end if;
  -- the day the line is wanted by, a calendar day; the document's save judges it against the document's date
  if coalesce(btrim(p_line ->> 'requested_on'), '') <> '' and public.document_day(p_line ->> 'requested_on') is null then
    v_missing := v_missing || (v_pre || 'requested_on');
  end if;
  -- where the price comes from, as the client says it: document_lines_priced takes only the word manual from it
  if coalesce(p_line ->> 'price_source', '') not in
       ('', 'negotiated_price', 'negotiated_discount', 'order_discount', 'promo', 'list', 'manual', 'none') then
    v_missing := v_missing || (v_pre || 'price_source');
  end if;
  if not public.document_address_choice_valid(p_line -> 'delivery_address') then
    v_missing := v_missing || (v_pre || 'delivery_address');
  end if;
  if not public.sales_policies_valid(p_line -> 'policies') then v_missing := v_missing || (v_pre || 'policies'); end if;
  if cardinality(v_missing) > 0 then
    return jsonb_build_object('line', null, 'missing', to_jsonb(v_missing));
  end if;
  return jsonb_build_object('missing', '[]'::jsonb, 'line', jsonb_strip_nulls(jsonb_build_object(
    'line_id', v_line_id, 'description', nullif(v_desc, ''),
    'quantity', trim_scale(nullif(v_qty, '')::numeric)::text,
    'unit_price', trim_scale(nullif(v_price, '')::numeric)::text, 'base_quantity', trim_scale(v_base::numeric)::text,
    'basis', v_basis, 'supply', v_supply,
    'unit', case when not v_no_unit then jsonb_build_object('code', btrim(v_unit ->> 'code'), 'label', btrim(v_unit ->> 'label'),
                               'un_ece_code', coalesce(v_unit ->> 'un_ece_code', '')) end,
    'vat_rate_id', v_rate,
    'service_id', v_service,
    'item_id', case when v_supply = 'goods' then nullif(p_line ->> 'item_id', '') end,
    'variant_id', case when v_supply = 'goods' then nullif(p_line ->> 'variant_id', '') end,
    -- #4996: the line number as typed or given, kept as text; document_lines_numbered judges it
    'line_no', nullif(btrim(coalesce(p_line ->> 'line_no', '')), ''),
    'requested_on', public.document_day(p_line ->> 'requested_on'),
    'price_source', nullif(p_line ->> 'price_source', ''),
    'policies', public.sales_policies_clean(p_line -> 'policies'),
    -- a charge: its code, whether the server made it, and the group of the lines one charge is split into
    'charge', case when v_charge is not null then jsonb_build_object('code', btrim(v_charge ->> 'code'),
      'auto', coalesce((v_charge ->> 'auto')::boolean, false),
      'group', lower(coalesce(v_charge ->> 'group', gen_random_uuid()::text))) end,
    -- which address the line's goods go to, as a choice alone; document_line_addresses_set copies the address
    'delivery_address', case when jsonb_typeof(p_line -> 'delivery_address') = 'object' then jsonb_build_object(
      'source', p_line #> '{delivery_address,source}', 'address_id', p_line #> '{delivery_address,address_id}') end)));
end
$function$;

-- the header key charges_declined
-- restates 1291: 3 of 92 lines change
CREATE OR REPLACE FUNCTION public.customer_order_header_clean(p_workspace_id uuid, p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_key text;
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_contact jsonb := p_header -> 'contact';
begin
  if p_header is null or p_header = 'null'::jsonb then
    return '{}'::jsonb;
  end if;
  if jsonb_typeof(p_header) <> 'object' then
    raise exception 'an order header is an object of named fields' using errcode = 'DKQ06', detail = 'header';
  end if;
  if coalesce(p_header -> 'order_type', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'order_type') <> 'string'
          or (p_header ->> 'order_type') not in ('sales', 'return', 'project', 'retail')) then
    raise exception 'an order is a sales, return, project or retail order' using errcode = 'DKQ06', detail = 'order_type';
  end if;
  if coalesce(p_header -> 'returns_order_id', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'returns_order_id') <> 'string' or (p_header ->> 'returns_order_id') !~ v_uuid) then
    raise exception 'the order returned is named by its identity' using errcode = 'DKQ06', detail = 'returns_order_id';
  end if;
  if coalesce(p_header -> 'project_id', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'project_id') <> 'string' or (p_header ->> 'project_id') !~ v_uuid) then
    raise exception 'the project is named by its identity' using errcode = 'DKQ06', detail = 'project_id';
  end if;
  -- the exact code of the reference: an amount is read with that currency's minor digits, so a code the reference does
  -- not hold could not be read at all
  if coalesce(p_header -> 'currency', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'currency') <> 'string'
          or not exists (select 1 from public.currency_reference c where c.code = p_header ->> 'currency')) then
    raise exception 'an order is in a currency of the reference' using errcode = 'DKQ06', detail = 'currency';
  end if;
  -- a word of the governed list; no method is said as null, never as an empty word, so a stored method is always one
  -- a payment could be recorded by
  if coalesce(p_header -> 'payment_method', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'payment_method') <> 'string'
          or not ((p_header ->> 'payment_method') = any (public.payment_method_ids()))) then
    raise exception 'an order is paid by a method of the list' using errcode = 'DKQ06', detail = 'payment_method';
  end if;
  -- the pattern says the whole rule, 0 to 100 with at most two decimals, so nothing else is ever read as a number
  if coalesce(p_header -> 'discount_percent', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'discount_percent') not in ('number', 'string')
          or (p_header ->> 'discount_percent') !~ '^(100(\.0{1,2})?|[0-9]{1,2}(\.[0-9]{1,2})?)$') then
    raise exception 'the discount on an order is 0 to 100 percent with at most two decimals' using errcode = 'DKQ06',
      detail = 'discount_percent';
  end if;
  -- the contact: what the copy holds, each part of its shape and length, as a contact of the customer would hold it;
  -- the e-mail in the address form the contacts take, so the copy can always be written to
  if coalesce(v_contact, 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(v_contact) <> 'object'
          or exists (select 1 from jsonb_object_keys(v_contact) k where k not in ('contact_id', 'name', 'email', 'phone'))
          or coalesce(jsonb_typeof(v_contact -> 'name'), 'null') <> 'string'
          or char_length(btrim(v_contact ->> 'name')) not between 1 and 120
          or coalesce(jsonb_typeof(v_contact -> 'contact_id'), 'null') not in ('null', 'string')
          or coalesce(v_contact ->> 'contact_id', '') !~ ('(' || v_uuid || ')|^$')
          or coalesce(jsonb_typeof(v_contact -> 'email'), 'null') not in ('null', 'string')
          or char_length(btrim(coalesce(v_contact ->> 'email', ''))) > 254
          or (btrim(coalesce(v_contact ->> 'email', '')) <> ''
              and btrim(v_contact ->> 'email') !~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$')
          or coalesce(jsonb_typeof(v_contact -> 'phone'), 'null') not in ('null', 'string')
          or char_length(btrim(coalesce(v_contact ->> 'phone', ''))) > 40) then
    raise exception 'an order names its contact by a name, and may give an e-mail and a phone' using errcode = 'DKQ06',
      detail = 'contact';
  end if;
  -- whether parts of the order may be delivered, and charges asked for: each on, off or left to the customer
  if not public.sales_policies_valid(p_header -> 'policies') then
    raise exception 'the policies of an order are the known ones, each on or off' using errcode = 'DKQ06', detail = 'policies';
  end if;
  -- how the goods change hands and where they go
  p_header := public.document_handover_clean(p_header);
  -- the automatic charges this order does without
  p_header := public.document_charges_declined_clean(p_header);
  -- A key sent as JSON null is let through: the save reads it as the removal of that key. The kind's keys are the
  -- order's, not the header's: checked above, then left out of what the header keeps.
  for v_key in select jsonb_object_keys(p_header - 'order_type' - 'returns_order_id' - 'project_id' - 'currency'
                                                 - 'payment_method' - 'contact' - 'discount_percent' - 'policies'
                                                 - 'delivery_mode' - 'addresses' - 'charges_declined') loop
    raise exception 'this order header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  return (p_header - 'order_type' - 'returns_order_id' - 'project_id')
         || case when p_header ->> 'discount_percent' is null then '{}'::jsonb
                 else jsonb_build_object('discount_percent', trim_scale((p_header ->> 'discount_percent')::numeric)::text) end
         || case when p_header ? 'policies'
                 then jsonb_build_object('policies', public.sales_policies_clean(p_header -> 'policies'))
                 else '{}'::jsonb end;
end;
$function$;

-- and in a quote
-- restates 1258
CREATE OR REPLACE FUNCTION public.customer_quote_header_clean(p_workspace_id uuid, p_header jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_key text;
begin
  if p_header is null or p_header = 'null'::jsonb then
    return '{}'::jsonb;
  end if;
  if jsonb_typeof(p_header) <> 'object' then
    raise exception 'a quote header is an object of named fields' using errcode = 'DKQ06', detail = 'header';
  end if;
  if coalesce(p_header -> 'requested_on', 'null'::jsonb) <> 'null'::jsonb
     and (jsonb_typeof(p_header -> 'requested_on') <> 'string' or public.document_day(p_header ->> 'requested_on') is null) then
    raise exception 'the day the goods are wanted by is a calendar day' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  -- how the goods change hands and where they go
  p_header := public.document_handover_clean(p_header);
  -- the automatic charges this quote does without
  p_header := public.document_charges_declined_clean(p_header);
  for v_key in select jsonb_object_keys(p_header - 'requested_on' - 'delivery_mode' - 'addresses' - 'charges_declined') loop
    raise exception 'this quote header field is unknown' using errcode = 'DKQ06', detail = 'header.' || v_key;
  end loop;
  if coalesce(p_header -> 'requested_on', 'null'::jsonb) <> 'null'::jsonb then
    return p_header || jsonb_build_object('requested_on', public.document_day(p_header ->> 'requested_on'));
  end if;
  return p_header;
end
$function$;

-- the saves work the charges out
-- restates 1293: 5 of 193 lines change
CREATE OR REPLACE FUNCTION public.save_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid, p_expected_version integer, p_subject uuid, p_ordered_on date, p_requested_on date, p_buyer_reference text, p_notes text, p_lines jsonb, p_header jsonb DEFAULT NULL::jsonb, p_one_time_party jsonb DEFAULT NULL::jsonb, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_lines jsonb;
  v_stored jsonb;
  v_discount_was numeric;
  v_header jsonb;
  v_on date;
  v_chk text[];
  v_party jsonb := nullif(p_one_time_party, 'null'::jsonb);
  v_made jsonb;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  if v_party is not null then
    if public.feature_effective(p_workspace_id, 'oneTimeCustomers') is not true then
      raise exception 'one-time customers are not switched on in this business' using errcode = 'DKQ10';
    end if;
    if jsonb_typeof(v_party) <> 'object' then
      raise exception 'a one-time customer is a party of named fields' using errcode = 'DKQ06', detail = 'one_time_party';
    end if;
    if p_order_id is null then
      if p_subject is not null then
        raise exception 'an order names a customer or a one-time customer, not both' using errcode = 'DKQ06',
          detail = 'one_time_party';
      end if;
      -- the save's request id makes the customer once: a retry after a lost answer finds the same row; the order is
      -- then the customer's as though it had been named
      v_made := public.billing_customer_create_once(p_workspace_id, v_party, p_request_id);
      p_subject := (v_made ->> 'id')::uuid;
      update public.members set one_time = true
       where id = p_subject and workspace_id = p_workspace_id and status = 'customer' and not one_time
         and not coalesce((v_made ->> 'replayed')::boolean, false);
      -- the request already made its order: that order is the answer, as it was the first time
      select * into v_o from public.customer_orders where workspace_id = p_workspace_id and subject_member_id = p_subject;
      if v_o.id is not null then
        select * into v_rev from public.customer_order_revisions r
         where r.order_id = v_o.id order by r.revision desc limit 1;
        return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version,
                                  'currency', public.customer_order_revision_currency(v_rev), 'replayed', true,
                                  'missing', to_jsonb(public.document_lines_missing(p_workspace_id, v_rev.lines)));
      end if;
    elsif p_subject is null then
      -- a later save of the draft may send the party alone: the order names its customer
      select o.subject_member_id into p_subject from public.customer_orders o
       where o.id = p_order_id and o.workspace_id = p_workspace_id;
    end if;
  elsif p_order_id is null and exists (select 1 from public.members m
                                        where m.id = p_subject and m.workspace_id = p_workspace_id and m.one_time) then
    -- a customer met once has its one order until the seller keeps it
    raise exception 'a one-time customer is named by its own order only' using errcode = 'DKQ03',
      detail = 'one_time_customer';
  end if;
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  v_lines := public.customer_quote_lines_clean(p_lines);
  v_header := public.customer_order_header_clean(p_workspace_id, p_header);
  -- the order's contact is one of its customer's, copied as it stands, or a person typed
  v_header := public.customer_order_contact_set(p_workspace_id, p_subject, v_header);
  -- the order has one currency: a line naming its own is refused, even when it names the order's; the lines were
  -- cleaned above, so they are an array
  v_chk := array(select 'line_' || x.pos || '_currency' from jsonb_array_elements(p_lines) with ordinality x(e, pos)
                  where jsonb_typeof(x.e) = 'object' and x.e ? 'currency' order by x.pos);
  if cardinality(v_chk) > 0 then
    raise exception 'an order line has no currency of its own' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
  end if;
  v_on := coalesce(p_ordered_on, public.workspace_today(p_workspace_id));
  if p_requested_on is not null and (p_requested_on < v_on or p_requested_on > v_on + 366) then
    raise exception 'the delivery date is out of range' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  if p_order_id is null then
    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, '[]'::jsonb);
    -- a new order's lines come from no quote line
    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, '[]'::jsonb);
    -- the order's day wanted replaces its lines' days
    v_lines := public.document_lines_dated(p_lines, v_lines, '[]'::jsonb, p_requested_on, v_on);
    if cardinality(v_chk) > 0 then
      raise exception 'the order is not complete' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
    end if;
    insert into public.customer_orders (workspace_id, subject_member_id)
    values (p_workspace_id, p_subject) returning * into v_o;
    -- what the customer gives fills only the keys the save does not name: a key named as null says "none" and keeps
    -- the customer's out; the nulls are then dropped, as every save drops them
    insert into public.customer_order_revisions
      (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, header)
    values (v_o.id, p_workspace_id, 1, v_on, p_requested_on, coalesce(btrim(p_buyer_reference), ''),
            coalesce(btrim(p_notes), ''), v_lines,
            public.document_addresses_set(p_workspace_id, p_subject,
              (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                 from jsonb_each(((public.customer_order_header_defaults(p_workspace_id, p_subject)
                                   || public.document_handover_defaults(p_workspace_id,
                                        coalesce(p_header ->> 'order_type', 'sales')))
                                  - array(select jsonb_object_keys(v_header))) || v_header) e
                where e.value <> 'null'::jsonb)))
    returning * into v_rev;
    -- the series exists before the first number, so the owner may set it first
    insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
    select p_workspace_id, 'order', d.prefix, d.date_part, d.reset
      from public.number_sequence_defaults('order') d
    on conflict (workspace_id, journal) do nothing;
  else
    select * into v_o from public.customer_orders
     where id = p_order_id and workspace_id = p_workspace_id for update;
    if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
    if v_o.subject_member_id is distinct from p_subject then
      raise exception 'an order keeps its customer' using errcode = 'DKQ03';
    end if;
    select * into v_rev from public.customer_order_revisions r
     where r.order_id = v_o.id and r.status = 'draft' order by r.revision desc limit 1 for update;
    if v_rev.id is null then
      raise exception 'no draft revision: amend the order first' using errcode = 'DKQ03';
    end if;
    if v_rev.draft_version is distinct from p_expected_version then
      raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
    end if;
    v_stored := v_rev.lines;
    v_discount_was := (v_rev.header ->> 'discount_percent')::numeric;
    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, v_rev.lines);
    -- each line keeps the quote line it came from, by its identity, whatever its number or place
    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, v_rev.lines);
    -- the order's day wanted replaces its lines' days; a line that sends none keeps the one stored for it
    v_lines := public.document_lines_dated(p_lines, v_lines, v_rev.lines, p_requested_on, v_on);
    if cardinality(v_chk) > 0 then
      raise exception 'the order is not complete' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
    end if;
    if v_party is not null then
      -- the party is the order's to edit only while its customer is one-time and the order was never confirmed: from
      -- the first confirmation on, the customer's own rules apply
      if v_o.status <> 'draft' or not exists (select 1 from public.members m where m.id = p_subject and m.one_time) then
        raise exception 'this order may no longer change its customer''s party' using errcode = 'DKQ03',
          detail = 'one_time_customer';
      end if;
      -- a billing customer has a name or a company, checked on the cleaned party before it is written, as when it was
      -- made: the table's own check would answer first, and in words no screen reads
      perform public.billing_manage_guard(p_workspace_id);
      v_made := public.billing_party_clean(v_party);
      if coalesce(v_made ->> 'company', '') = '' and coalesce(v_made ->> 'first_name', '') = ''
         and coalesce(v_made ->> 'last_name', '') = '' then
        raise exception 'a billing customer needs a name or a company' using errcode = 'DKU03';
      end if;
      perform public.billing_party_save_v1(p_workspace_id, p_subject, v_party);
      -- the customer's own address was typed with this order, so the order's copy of it is taken again
      if v_rev.header #>> '{addresses,delivery,source}' = 'customer' then
        v_rev.header := v_rev.header || '{"addresses": {"delivery": {"source": "customer"}}}'::jsonb;
      end if;
      -- and so is each line's
      v_stored := (select jsonb_agg(case when e #>> '{delivery_address,source}' = 'customer'
                                         then e || '{"delivery_address": {"source": "customer"}}'::jsonb else e end order by i)
                     from jsonb_array_elements(v_stored) with ordinality t(e, i));
    end if;
    update public.customer_order_revisions set
      ordered_on = v_on, requested_on = p_requested_on,
      buyer_reference = coalesce(btrim(p_buyer_reference), ''),
      notes = coalesce(btrim(p_notes), ''), lines = v_lines,
      -- no header sent keeps the stored one, so a save of an app that knows no header loses no key a newer app wrote;
      -- a header sent is merged key by key, and a key sent as null is removed
      header = public.document_addresses_set(p_workspace_id, p_subject, case when p_header is null then v_rev.header
                    else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                            from jsonb_each(v_rev.header || v_header) e where e.value <> 'null'::jsonb) end),
      draft_version = draft_version + 1
     where id = v_rev.id returning * into v_rev;
  end if;
  -- every save states the draft's currency, so a draft never leaves it to be guessed
  v_rev := public.customer_order_currency_set(p_workspace_id, v_o, v_rev);
  perform public.customer_order_discount_check(p_workspace_id, v_o.id, v_rev.header);
  -- priced only now: the currency the save sent may not be the one the draft is in, and a price is configured in the
  -- business's currency alone. A new order has no stored lines to compare with.
  v_lines := public.document_lines_priced(p_workspace_id, p_subject, p_lines,
                                          public.document_line_addresses_set(p_workspace_id, p_subject, p_lines, v_lines,
                                                                             v_stored, v_rev.header), v_stored, v_on,
                                          v_rev.header ->> 'currency',
                                          coalesce(p_header ->> 'returns_order_id', v_o.returns_order_id::text), v_o.id,
                                          (v_rev.header ->> 'discount_percent')::numeric, v_discount_was);
  -- the charges come last: until here every step finds a line by its place in what was sent
  v_lines := public.document_charges_set(p_workspace_id, p_subject, p_lines, v_lines, v_stored, v_rev.header, v_on,
                                         v_rev.header ->> 'currency',
                                         case when p_header ? 'order_type' then coalesce(p_header ->> 'order_type', 'sales')
                                              else v_o.order_type end);
  update public.customer_order_revisions set lines = v_lines where id = v_rev.id returning * into v_rev;
  -- the kind is the order's own: its keys are written on the order, never kept in the revision's header
  v_o := public.customer_order_type_set(p_workspace_id, v_o, p_header, v_lines);
  -- the answer says the currency the draft is in: a draft never confirmed takes the business's, whatever was sent,
  -- so the editor shows the currency the server kept
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version,
                            'currency', v_rev.header ->> 'currency',
                            'missing', to_jsonb(public.document_lines_missing(p_workspace_id, v_rev.lines)));
end;
$function$;

-- restates 1291: 2 of 111 lines change
CREATE OR REPLACE FUNCTION public.save_customer_quote_draft_v1(p_workspace_id uuid, p_quote_id uuid, p_expected_version integer, p_subject uuid, p_issued_on date, p_valid_until date, p_buyer_reference text, p_purchase_order text, p_notes text, p_lines jsonb, p_header jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_lines jsonb;
  v_header jsonb;
  v_wanted date;
  v_on date;
  v_until date;
  v_default integer;
  v_max integer;
  v_chk text[];
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  v_lines := public.customer_quote_lines_clean(p_lines);
  v_header := public.customer_quote_header_clean(p_workspace_id, p_header);
  v_on := coalesce(p_issued_on, public.workspace_today(p_workspace_id));
  -- the business's own validity: the registry's default is the fallback
  v_max := (public.setting_value(p_workspace_id, 'quotes.max_validity_days') #>> '{}')::int;
  v_default := least((public.setting_value(p_workspace_id, 'quotes.default_validity_days') #>> '{}')::int, v_max);
  v_until := coalesce(p_valid_until, v_on + v_default);
  if v_until < v_on or v_until > v_on + v_max then
    raise exception 'the validity is out of range' using errcode = 'DKQ06', detail = 'valid_until';
  end if;
  if p_quote_id is not null then
    select * into v_q from public.customer_quotes
     where id = p_quote_id and workspace_id = p_workspace_id for update;
    if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
    if v_q.subject_member_id is distinct from p_subject then
      raise exception 'a quote keeps its customer' using errcode = 'DKQ03';
    end if;
    select * into v_rev from public.customer_quote_revisions r
     where r.quote_id = v_q.id and r.status = 'draft' order by r.revision desc limit 1 for update;
    if v_rev.id is null then
      raise exception 'no draft revision: amend the quote first' using errcode = 'DKQ03';
    end if;
    if v_rev.draft_version is distinct from p_expected_version then
      raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
    end if;
  end if;
  -- no header sent keeps the stored one, so a save of an app that knows no header loses no key; a header sent is merged
  -- key by key, and a key sent as null is removed
  v_header := case when p_header is null then coalesce(v_rev.header, '{}'::jsonb)
                   else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                           from jsonb_each(coalesce(v_rev.header, '{}'::jsonb) || v_header) e
                          where e.value <> 'null'::jsonb) end;
  -- a new quote that does not name how its goods change hands takes the business's way; named as null it stays unsaid
  if p_quote_id is null and (p_header ? 'delivery_mode') is not true then
    v_header := public.document_handover_defaults(p_workspace_id, 'sales') || v_header;
  end if;
  v_header := public.document_addresses_set(p_workspace_id, p_subject, v_header);
  -- the quote's day wanted replaces its lines' days, as an order's does
  v_wanted := public.document_day(v_header ->> 'requested_on');
  if v_wanted < v_on then
    raise exception 'the day wanted is before the quote''s date' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  if v_wanted > public.document_day_latest(v_on) then
    raise exception 'the day wanted is too far from the quote''s date' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  v_lines := public.document_lines_dated(p_lines, v_lines, coalesce(v_rev.lines, '[]'::jsonb), v_wanted, v_on);
  -- a line's own day has the same limit, and each line past it is named
  select array_agg('line_' || i || '_requested_on' order by i) into v_chk
    from jsonb_array_elements(v_lines) with ordinality t(e, i)
   where public.document_day(e ->> 'requested_on') > public.document_day_latest(v_on);
  if cardinality(v_chk) > 0 then
    raise exception 'a line is wanted too far from the quote''s date' using errcode = 'DKQ06',
      detail = array_to_string(v_chk, ',');
  end if;
  v_lines := public.document_line_addresses_set(p_workspace_id, p_subject, p_lines, v_lines, v_rev.lines, v_header);
  -- every line that is not a typed price takes the configured one on the quote's date
  v_lines := public.document_lines_priced(p_workspace_id, p_subject, p_lines, v_lines, coalesce(v_rev.lines, '[]'::jsonb),
                                          v_on, null, null, null);
  v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, coalesce(v_rev.lines, '[]'::jsonb));
  if cardinality(v_chk) > 0 then
    raise exception 'the quote is not complete' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
  end if;
  -- the charges come last: until here every step finds a line by its place in what was sent
  v_lines := public.document_charges_set(p_workspace_id, p_subject, p_lines, v_lines, v_rev.lines, v_header, v_on, null, null);
  if p_quote_id is null then
    insert into public.customer_quotes (workspace_id, subject_member_id)
    values (p_workspace_id, p_subject) returning * into v_q;
    insert into public.customer_quote_revisions
      (quote_id, workspace_id, revision, issued_on, valid_until, buyer_reference, purchase_order, notes, lines, header)
    values (v_q.id, p_workspace_id, 1, v_on, v_until, coalesce(btrim(p_buyer_reference), ''),
            coalesce(btrim(p_purchase_order), ''), coalesce(btrim(p_notes), ''), v_lines, v_header)
    returning * into v_rev;
    -- the series exists before the first number, so the owner may set it first
    insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
    select p_workspace_id, 'quote', d.prefix, d.date_part, d.reset
      from public.number_sequence_defaults('quote') d
    on conflict (workspace_id, journal) do nothing;
  else
    update public.customer_quote_revisions set
      issued_on = v_on, valid_until = v_until,
      buyer_reference = coalesce(btrim(p_buyer_reference), ''),
      purchase_order = coalesce(btrim(p_purchase_order), ''),
      notes = coalesce(btrim(p_notes), ''), lines = v_lines, header = v_header,
      draft_version = draft_version + 1
     where id = v_rev.id returning * into v_rev;
  end if;
  return jsonb_build_object('quote_id', v_q.id, 'revision', v_rev.revision, 'version', v_rev.draft_version,
                            'missing', to_jsonb(public.document_lines_missing(p_workspace_id, v_rev.lines)));
end
$function$;

-- the order of a quote does without what the quote did without
-- restates 1291
CREATE OR REPLACE FUNCTION public.create_order_from_quote_v1(p_workspace_id uuid, p_quote_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_o public.customer_orders;
  v_new public.customer_order_revisions;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  -- the quote row is the lock: two requests for the same quote meet here
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  select * into v_o from public.customer_orders o where o.origin_quote_id = v_q.id;
  if v_o.id is not null then
    return jsonb_build_object('order_id', v_o.id, 'status', v_o.status, 'replayed', true);
  end if;
  if v_q.status = 'draft' then
    perform public.document_lines_complete(p_workspace_id, (select r.lines from public.customer_quote_revisions r
                                             where r.quote_id = v_q.id and r.status = 'draft'));
  end if;
  if v_q.status <> 'accepted' then
    raise exception 'only an accepted quote becomes an order' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.customer_quote_conversions c where c.quote_id = v_q.id)
     or exists (select 1 from public.standalone_invoice_drafts d
                 where d.origin_quote_id = v_q.id and d.status = 'issued') then
    raise exception 'this quote was already invoiced' using errcode = 'DKQ03';
  end if;
  select r.* into v_rev from public.customer_quote_decisions d
    join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = v_q.id;
  insert into public.customer_orders (workspace_id, subject_member_id, origin_quote_id)
  values (p_workspace_id, v_q.subject_member_id, v_q.id)
  returning * into v_o;
  insert into public.customer_order_revisions
    (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, payment_term_profile_id,
     header)
  values (v_o.id, p_workspace_id, 1, public.workspace_today(p_workspace_id),
          -- the quote's day wanted, unless it is already past on the order's date or beyond the limit from it
          (select d from (select public.document_day(v_rev.header ->> 'requested_on') d) x
            where x.d between public.workspace_today(p_workspace_id)
                          and public.document_day_latest(public.workspace_today(p_workspace_id))),
          coalesce(nullif(v_rev.purchase_order, ''), v_rev.buyer_reference), v_rev.notes,
          public.document_lines_past_dropped(public.customer_order_lines_from_quote(v_rev), public.workspace_today(p_workspace_id)),
          v_rev.payment_term_profile_id,
          -- the quote's way of handing over and its addresses as it holds them; a quote that says no way leaves the
          -- order a new document, which takes the business's
          public.document_addresses_set(p_workspace_id, v_q.subject_member_id,
            public.customer_order_header_defaults(p_workspace_id, v_q.subject_member_id)
            || case when v_rev.header ? 'delivery_mode'
                    then jsonb_build_object('delivery_mode', v_rev.header -> 'delivery_mode')
                    else public.document_handover_defaults(p_workspace_id, 'sales') end
            || case when v_rev.header ? 'addresses'
                    then jsonb_build_object('addresses', v_rev.header -> 'addresses') else '{}'::jsonb end
            -- a charge the quote does without does not come back with the first save of its order
            || case when v_rev.header ? 'charges_declined'
                    then jsonb_build_object('charges_declined', v_rev.header -> 'charges_declined') else '{}'::jsonb end
            || jsonb_build_object('currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id))))
  returning * into v_new;
  insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
  select p_workspace_id, 'order', d.prefix, d.date_part, d.reset
    from public.number_sequence_defaults('order') d
  on conflict (workspace_id, journal) do nothing;
  return jsonb_build_object('order_id', v_o.id, 'status', v_o.status, 'revision', v_new.revision,
                            'version', v_new.draft_version, 'replayed', false);
end
$function$;

-- The six functions stated anew keep the rights they had.
revoke execute on function public.customer_quote_line_clean(jsonb, integer) from public, anon, authenticated;
revoke execute on function public.customer_order_header_clean(uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.customer_quote_header_clean(uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.save_customer_order_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb,
  jsonb, jsonb, uuid) from public, anon;
revoke execute on function public.save_customer_quote_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, text, jsonb, jsonb)
  from public, anon;
revoke execute on function public.create_order_from_quote_v1(uuid, uuid) from public, anon;

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('deliveryCharges', 'salesOrders', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.deliveryCharges', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.salesOrders"],"process":"billingPayments"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the builtin template association_fr names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectSchedule":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- the addition orders lists deliveryCharges (dart run tool/build_setup_steps.dart)
-- restates 1393
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["autoCheckInOut","nfcSeatTags","capacityKpi"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","numberSequences","workspaceStatus","invoiceSettlement","invoiceJourney","invoicingWizard","invoiceEmail","standaloneInvoicing","billingCustomers","paymentTermProfiles","invoiceCreditNotes"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","scheduledExpenses","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"statements"}]},{"level":"full","features":["purchases","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","unitsOfMeasure"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary","dataTakeOn"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":3,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","for_places":true,"features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","for_places":true,"features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","for_places":true,"features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]},{"addition":"sessions","process":"money","needs":"statements","features":["sessions","sessionPasses","sessionNotices","sessionAppointments","sessionRequests"]},{"addition":"teachers","process":"money","needs":"statements","features":["sessionRoomReservations","sessionRoomHire","sessionFreelanceFees"]},{"addition":"member_invoices","process":"money","needs":"invoices","features":["usageRecords","expenseRepartitionWizard","memberPaymentTerms","usageReport","subscriptionInvoices","usageInvoices","expenseRepartition","settlementFold","useCatalogue"]},{"addition":"quotes","process":"money","needs":"invoices","features":["customerQuotes"]},{"addition":"orders","process":"money","needs":"invoices","features":["salesOrders","oneTimeCustomers","deliveryCharges"]},{"addition":"projects","process":"money","needs":"invoices","features":["serviceFulfilment","projectSchedule"]},{"addition":"till","process":"money","needs":"invoices","features":["counterReceipts","counterTillSessions","counterOfflineCash","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","counterStockOnKeys","tillCategories","counterTagSales","counterTseDe","counterIscaFr"]},{"addition":"premises","process":"purchases","needs":"full","features":["premisesLease","assetRegister"]},{"addition":"sites","process":"operations","needs":"basic","features":["multiSite"]},{"addition":"client_records","process":"community","needs":"basic","features":["clientRecords"]},{"addition":"staff","process":"community","needs":"basic","features":["memberAbsences","employees"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design","member_invoices"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock","member_invoices","sites","client_records","staff"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

select public.set_deskilo_schema_version(1395);
