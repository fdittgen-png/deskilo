-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no call changes its name, its parameters or the shape of its answer; the answer about a closed period names one thing more)
--
-- What a month's invoice is made of, and whose name stands on it (#5943, #5945).
--
-- 1. A month that holds credits alone makes no document: an approved expense of an owner who works alone, or a payment without
--    an invoice. invoice_lines_for with a kind answers no line for it, and every way to an invoice of the month asks it: the night
--    run, the issue by hand, the request that waits for an approval, and the list of who has a month to invoice. The credit stays
--    on the account. preview_invoice goes on naming it, because the figures of an account are read there. A replacement takes the
--    place of a document that stands, so it reads the lines as they are.
--
-- 2. An invoice names a person as its issuer only when that person may issue invoices of the business and is not its customer.
--    Otherwise the business issued it: somebody who buys online presses the button, and does not invoice themselves. Who pressed
--    stays in issuer_member_id. The signature covers the name that is stored. No stored invoice changes.
--
-- 3. A closed period says who closed it.

create or replace function pg_temp.fees_patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DKG11';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;
revoke execute on function pg_temp.fees_patch(text, text[]) from public, anon;

-- 1. Credits alone make no document
-- restates 1319
CREATE OR REPLACE FUNCTION public.invoice_lines_for(p_member_id uuid, p_period text, p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_all jsonb;
  v_out jsonb := '[]'::jsonb;
  v_line jsonb;
begin
  v_all := public.invoice_lines_for(p_member_id, p_period);
  for v_line in select * from jsonb_array_elements(v_all) loop
    if p_kind = 'full' then
      v_out := v_out || v_line;
    elsif p_kind = 'subscription' and v_line->>'kind' = 'subscription' then
      v_out := v_out || v_line;
    elsif p_kind = 'usage' and v_line->>'kind' is distinct from 'subscription' then
      v_out := v_out || v_line;
    end if;
  end loop;
  -- Credits alone make no document: they stay on the account, for a reimbursement or another invoice.
  if not exists (select 1 from jsonb_array_elements(v_out) l where (l ->> 'amount_cents')::int > 0) then
    return '[]'::jsonb;
  end if;
  return v_out;
end;
$function$;
revoke execute on function public.invoice_lines_for(uuid, text, text) from public, anon, authenticated;

select pg_temp.fees_patch('public.preview_invoices_v1(uuid, text, uuid[])', array[
  array['public.invoice_lines_for(v_id, p_period);', 'public.invoice_lines_for(v_id, p_period, ''full'');']]);

-- 2. Whose name stands on an invoice
create function public.invoice_issued_by(p_workspace_id uuid, p_actor public.members, p_customer uuid, p_business text)
 returns text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(
    (select nullif(pr.display_name, '')
       from public.profiles pr
      where pr.id = p_actor.user_id
        and p_actor.workspace_id = p_workspace_id
        and p_actor.id is distinct from p_customer
        and not exists (select 1 from public.members c where c.id = p_customer and c.user_id = p_actor.user_id)
        and (p_actor.is_owner or public.member_has_permission(p_actor.id, 'issueInvoices'))),
    p_business, '');
$function$;
revoke execute on function public.invoice_issued_by(uuid, public.members, uuid, text) from public, anon, authenticated;
comment on function public.invoice_issued_by(uuid, public.members, uuid, text) is
  'The issuer an invoice names: the person who made it when they may issue invoices of the business and are not its customer, else the business.';

select pg_temp.fees_patch('public.create_invoice(uuid, uuid, text, uuid, boolean, text, boolean, text, text, text)', array[
  array['  v_lines := public.invoice_lines_for(p_member_id, p_period, p_kind);',
'  if p_replaces is null then
    v_lines := public.invoice_lines_for(p_member_id, p_period, p_kind);
  else
    -- what takes the place of a document that stands states its month as it is, credits alone included
    select coalesce(jsonb_agg(t.line order by t.ord), ''[]''::jsonb) into v_lines
      from jsonb_array_elements(public.invoice_lines_for(p_member_id, p_period)) with ordinality as t(line, ord)
     where p_kind = ''full'' or (p_kind = ''subscription'') = (t.line ->> ''kind'' is not distinct from ''subscription'');
  end if;'],
  array['  v_id := gen_random_uuid();
',
'  v_issuer_name := public.invoice_issued_by(p_workspace_id, v_actor, v_subject.id, v_workspace.name);
  v_id := gen_random_uuid();
']]);

select pg_temp.fees_patch('public.standalone_invoice_issue_core(uuid, public.members, public.standalone_invoice_drafts)', array[
  array['  select coalesce(display_name, '''') into v_issuer_name from public.profiles where id = p_actor.user_id;
  -- a guest who buys has no profile here: the business issues to them in its own name, never an invoice without an issuer
  if not found then
    v_issuer_name := v_ws.name;
  end if;',
'  v_issuer_name := public.invoice_issued_by(p_workspace_id, p_actor, v_subject.id, v_ws.name);']]);

do $do$
declare
  v_fn text;
  v_old text := 'select coalesce(display_name, '''') into v_issuer_name from public.profiles where id = p_actor.user_id;';
  v_guest text := '
  -- no profile behind the acting record (a guest''s purchase): the business''s name as the corrected invoice froze it
  if not found then
    v_issuer_name := v_inv.workspace_name;
  end if;';
begin
  foreach v_fn in array array['invoice_credit_note_lines_core', 'invoice_credit_note_whole_core'] loop
    perform pg_temp.fees_patch((select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_fn),
      array[array[v_old || v_guest, 'v_issuer_name := public.invoice_issued_by(p_workspace_id, p_actor, v_inv.member_id, v_inv.workspace_name);']]);
  end loop;
  foreach v_fn in array array['session_deposit_compensation_issue', 'session_deposit_indemnity_issue'] loop
    perform pg_temp.fees_patch((select p.oid::regprocedure::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_fn),
      array[array[v_old, 'v_issuer_name := public.invoice_issued_by(p_deposit.workspace_id, p_actor, v_inv.member_id, v_inv.workspace_name);']]);
  end loop;
end
$do$;

-- restates 0148: 11 of 170 lines change
-- (the issuer it names, and a code for each refusal, whose words stay)
CREATE OR REPLACE FUNCTION public.settle_invoices(p_workspace_id uuid, p_member_id uuid, p_invoice_ids uuid[], p_note text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_subject public.members;
  v_workspace public.workspaces;
  v_latest public.invoices;
  v_lines jsonb := '[]'::jsonb;
  v_settles jsonb := '[]'::jsonb;
  v_vat jsonb;
  v_zero_category text;
  v_total int := 0;
  v_count int;
  v_number text;
  v_id uuid;
  v_signature text;
  v_issuer_name text;
  v_src public.invoices;
  v_line jsonb;
  v_n int := 0;
  v_has_policy boolean;
begin
  -- #816 — the matrix alone decides; the feature must be on.
  v_actor := public.issuing_member(p_workspace_id);
  select * into v_workspace from public.workspaces where id = p_workspace_id;
  if not public.feature_effective_in(v_workspace.feature_flags, 'invoiceSettlement') then
    raise exception 'invoice settlement is not enabled' using errcode = 'DKN01';
  end if;

  select * into v_subject from public.members
    where id = p_member_id and workspace_id = p_workspace_id
      and status = 'active' and not is_kiosk;
  if v_subject.id is null then raise exception 'unknown subject member' using errcode = 'DKN04'; end if;

  if p_invoice_ids is null or array_length(p_invoice_ids, 1) is null
     or array_length(p_invoice_ids, 1) < 2 then
    raise exception 'settle at least two invoices' using errcode = 'DKN02';
  end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  for v_src in
    select * from public.invoices
     where id = any(p_invoice_ids)
     order by issued_at, number
  loop
    v_n := v_n + 1;
    if v_src.workspace_id <> p_workspace_id then
      raise exception 'invoice % is not in this workspace', v_src.number using errcode = 'DKN04';
    end if;
    if v_src.member_id <> p_member_id then
      raise exception 'invoice % belongs to another member', v_src.number using errcode = 'DKN02';
    end if;
    if v_src.voided_at is not null then
      raise exception 'invoice % is void', v_src.number using errcode = 'DKN02';
    end if;
    if v_src.settled_by_invoice_id is not null then
      raise exception 'invoice % is already settled', v_src.number using errcode = 'DKN02';
    end if;
    if v_src.kind = 'settlement' then
      raise exception 'invoice % is itself a settlement', v_src.number using errcode = 'DKN02';
    end if;
    if exists (select 1 from public.invoice_matches m
                where m.invoice_id = v_src.id) then
      raise exception 'invoice % already has a payment', v_src.number using errcode = 'DKN02';
    end if;

    v_total := v_total + v_src.total_cents;
    -- #831 — every position of the source, tagged with where it came
    -- from, so the regrouping reads as the invoices it replaces.
    for v_line in select * from jsonb_array_elements(v_src.lines) loop
      v_lines := v_lines || (v_line || jsonb_build_object(
        'source_number', v_src.number,
        'source_id', v_src.id));
    end loop;
    v_settles := v_settles || jsonb_build_object(
      'invoice_id', v_src.id,
      'number', v_src.number,
      'period', v_src.period,
      'kind', v_src.kind,
      'issued_at', v_src.issued_at,
      'total_cents', v_src.total_cents,
      'currency', v_src.currency,
      'lines', v_src.lines,
      'vat_totals', v_src.vat_totals);
    v_latest := v_src;
  end loop;

  if v_n <> array_length(p_invoice_ids, 1) then
    raise exception 'unknown invoice in the selection' using errcode = 'DKN04';
  end if;

  -- The VAT breakdown of the carried lines, as create_invoice (0142)
  -- builds it: one entry per rate, charges only.
  v_zero_category := public.vat_zero_category(
    p_workspace_id, coalesce(v_workspace.vat_regime, 'not_subject'), public.workspace_today(p_workspace_id));
  with charges as (
    select coalesce((l->>'vat_percent')::numeric, 0) as percent,
           (l->>'amount_cents')::int as gross,
           round((l->>'amount_cents')::int * 100.0
                 / (100 + coalesce((l->>'vat_percent')::numeric, 0)))::int as net
      from jsonb_array_elements(v_lines) l
     where (l->>'amount_cents')::int > 0
  ), by_rate as (
    select percent, sum(gross)::int as gross, sum(net)::int as net
      from charges group by percent
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'percent', percent,
      'category', case when percent > 0 then 'S' else v_zero_category end,
      'gross_cents', gross,
      'net_cents', net,
      'vat_cents', gross - net) order by percent desc), '[]'::jsonb)
    into v_vat from by_rate;

  v_issuer_name := public.invoice_issued_by(p_workspace_id, v_actor, v_subject.id, v_workspace.name);

  v_number := public.next_document_number(p_workspace_id, 'invoice');

  v_id := gen_random_uuid();
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_workspace_id::text, v_subject.id::text,
      v_lines::text, v_total::text, v_settles::text,
      public.business_now(p_workspace_id)::date::text, 'settlement'),
      'UTF8'), 'sha256'), 'hex');

  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     parties, vat_totals, kind, settles)
  values
    (v_id, p_workspace_id, p_member_id, v_actor.id, v_number,
     null, coalesce(nullif(p_note, ''), v_number),
     v_lines, v_total, v_latest.currency,
     v_latest.member_name, v_latest.member_address,
     v_latest.workspace_name, v_latest.workspace_address,
     v_issuer_name, v_signature,
     v_latest.parties,
     v_vat, 'settlement', v_settles);

  update public.invoices
     set settled_by_invoice_id = v_id
   where id = any(p_invoice_ids);

  v_has_policy := exists (
    select 1 from public.validation_policies vp
    where vp.workspace_id = p_workspace_id
      and (vp.event_type = 'invoice_payment' or vp.event_type is null));
  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     payload, status, decided_at)
  values
    (p_workspace_id, 'invoice_payment', 'submitted', v_actor.id, p_member_id,
     jsonb_build_object(
       'invoice_id', v_id, 'number', v_number, 'kind', 'settlement',
       'amount_cents', v_total, 'currency', v_latest.currency,
       'settled_count', v_n,
       'settled_numbers', (select jsonb_agg(s->>'number')
                             from jsonb_array_elements(v_settles) s)),
     case when v_has_policy then 'pending' else 'confirmed' end,
     case when v_has_policy then null else public.business_now(p_workspace_id) end);

  return v_id;
end;
$function$;
revoke execute on function public.settle_invoices(uuid, uuid, uuid[], text) from public, anon;

-- 3. Who closed a period
-- restates 0504
create or replace function public.book_period_json(p public.book_periods)
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select jsonb_build_object('id', p.id, 'period_from', p.period_from, 'period_to', p.period_to,
    'reason', p.reason, 'closed_at', p.closed_at, 'reopened_at', p.reopened_at,
    'reopen_reason', p.reopen_reason,
    'closed_by', coalesce((select pr.display_name from public.members m join public.profiles pr on pr.id = m.user_id
                            where m.id = p.closed_by_member_id and not public.member_profile_closed(m.id)), ''));
$function$;
revoke execute on function public.book_period_json(public.book_periods) from public, anon, authenticated;

select public.set_deskilo_schema_version(1604);
