-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A payment is recorded on its invoice in one step.
--
--   * take_invoice_payment_v1 books the payment on its day and matches it with the invoice in the same transaction. A part
--     leaves the rest open, what is above the amount due stays the customer's credit, and a business with a rule for
--     payments gets the payment as a request that waits for its approval. So does a payment on one's own invoice, where
--     a second person can decide it.
--   * A payment can be made by cheque.
--   * With "Owner may validate their own" the owner's own request about themselves is theirs to decide, also while
--     somebody else could.
--   * A credit note whose invoice used it up before the rest was written off is no credit on the customer's statement.
--
-- An app of the last release calls none of the new and reads the statement as before.

-- ── the ways a payment is made ────────────────────────────────────────────
-- The words of a payment method, as the app's PaymentMethod writes them.
-- restates 1248: the cheque
create or replace function public.payment_method_ids()
returns text[] language sql immutable set search_path to 'public' as $function$
  select array['bank_transfer', 'cash', 'paypal', 'twint', 'card', 'other', 'wero', 'lydia', 'wise', 'cheque'];
$function$;
revoke execute on function public.payment_method_ids() from public, anon;
grant execute on function public.payment_method_ids() to authenticated;

-- ── the payment of an invoice ─────────────────────────────────────────────
-- Records that p_invoice_id was paid p_amount_cents on p_paid_on by p_method, for whoever may issue invoices. The answer
-- names the payment (null while it waits to be booked), its state ('booked' or 'waiting'), the request that waits, what
-- was matched, what is still due and what is above it. While the state is 'waiting' the amounts are those of its approval.
create or replace function public.take_invoice_payment_v1(
  p_workspace_id uuid, p_invoice_id uuid, p_amount_cents integer, p_method text, p_paid_on date, p_note text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare
  v_actor public.members;
  v_today date := public.workspace_today(p_workspace_id);
  v_paid_on date := coalesce(p_paid_on, v_today);
  v_note text := btrim(coalesce(p_note, ''));
  v_currency text;
  v_digest text;
  v_done jsonb;
  v_invoice public.invoices;
  v_blocker text;
  v_due bigint;
  v_part int;
  v_event public.events;
  v_waits boolean;
  v_waiting uuid;
  v_ledger uuid;
begin
  perform public.mcp_require_native();
  v_actor := public.issuing_member(p_workspace_id);
  if p_request_id is null then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'request_id_missing'), 'a payment names its request id');
  end if;
  -- One request id, one payment: the same request again is answered as before, with other values it is refused.
  v_digest := md5(jsonb_build_array(p_invoice_id, p_amount_cents, p_method, p_paid_on, p_note)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'take_invoice_payment', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if p_amount_cents is null or p_amount_cents <= 0 then
    perform public.refuse('DKC07', jsonb_build_object('reason', 'not_positive'), 'amount must be positive');
  end if;
  if coalesce(p_method, '') <> '' and not (p_method = any (public.payment_method_ids())) then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'method_unknown'), 'unknown payment method');
  end if;
  if v_paid_on > v_today then
    perform public.refuse('DKC17', jsonb_build_object('reason', 'paid_on_future'), 'payment date is in the future');
  end if;
  -- Locked before its amount due is read: a second payment at the same moment waits and reads what the first one left.
  select * into v_invoice from public.invoices i
   where i.id = p_invoice_id and i.workspace_id = p_workspace_id for update;
  if v_invoice.id is null then
    raise exception 'unknown invoice' using errcode = 'DKB02';
  end if;
  v_blocker := public.invoice_match_blocker(p_invoice_id);
  if v_blocker is not null then
    raise exception 'this invoice takes no payment: %', v_blocker
      using errcode = case v_blocker when 'voided' then 'DKI03' when 'settled' then 'DKI04' else 'DKI06' end;
  end if;
  select upper(w.currency_code) into v_currency from public.workspaces w where w.id = p_workspace_id;
  if upper(v_invoice.currency) is distinct from v_currency then
    raise exception 'a payment in % does not settle an invoice in %', v_currency, v_invoice.currency using errcode = 'DKC11';
  end if;
  v_due := public.invoice_still_due_cents(p_invoice_id);
  v_part := least(v_due, p_amount_cents)::int;

  -- The payment is an event like every recorded payment: it holds the way it was paid, and its credit is booked from it.
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_workspace_id, 'payment', 'submitted', v_actor.id, v_invoice.member_id, jsonb_build_object(
            'amount_cents', p_amount_cents, 'note', v_note, 'method', coalesce(p_method, ''), 'paid_on', v_paid_on,
            'period', to_char(v_paid_on, 'YYYY-MM'), 'allocation_mode', 'explicit', 'currency', v_currency), 'pending')
  returning * into v_event;
  if v_invoice.member_id = v_actor.id then
    -- One's own invoice: a second person decides, where there is one. An owner who is alone, or whose rule lets them
    -- validate their own, decides at once, and the decision is kept like any other.
    v_waits := not (public.request_decided_alone(v_event, v_actor.id) or exists (
      select 1 from public.effective_validation_policy(p_workspace_id, 'payment') r
       where v_actor.is_owner and r.owner_may_self_validate and r.required_count <= 1 and not coalesce(r.sequential, false)));
    if not v_waits then
      perform public.respond_to_event(v_event.id, true);
    end if;
  elsif public.settle_recorded_event(v_event.id) then
    v_waits := false;
  else
    v_waits := exists (select 1 from public.effective_validation_policy(p_workspace_id, 'payment'));
    if not v_waits then
      update public.events set status = 'confirmed', decided_at = now() where id = v_event.id;
      perform public.event_ledger_entry(v_event);
    end if;
  end if;

  if v_waits then
    -- Nothing is booked yet: the payment names its invoice and pays it once it is approved. An invoice that is already in
    -- a payment on its way is not put in a second one.
    if exists (select 1 from public.open_claim_invoices(p_workspace_id) o where o.invoice_id = p_invoice_id) then
      raise exception '% is already in another payment', v_invoice.number using errcode = 'DKC06';
    end if;
    update public.events set payload = payload || jsonb_build_object('claim', jsonb_build_array(
           jsonb_build_object('invoice_id', v_invoice.id, 'number', v_invoice.number)))
     where id = v_event.id;
    v_waiting := v_event.id;
  else
    select le.id into v_ledger from public.ledger_entries le where le.event_id = v_event.id;
    -- only the part that is due is matched: the rest of the payment stays on the customer's account
    perform public.match_invoice_part(v_actor, p_invoice_id, v_ledger,
      case when v_part = v_due then 'exact' else 'under_accepted' end,
      case when v_part < v_due and v_note = '' then 'Part of ' || v_invoice.number else v_note end, v_part);
    -- a rule for the payments of invoices: the match waits
    select e.id into v_waiting
      from public.invoice_match_payments p join public.events e on e.id = p.event_id
     where p.payment_ledger_id = v_ledger and p.invoice_id = p_invoice_id and e.status = 'pending';
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'take_invoice_payment', v_digest, jsonb_build_object(
    'invoice_id', p_invoice_id, 'payment_id', v_ledger,
    'state', case when v_waiting is null then 'booked' else 'waiting' end, 'waiting_event_id', v_waiting,
    'matched_cents', v_part, 'due_after_cents', v_due - v_part, 'excess_cents', p_amount_cents - v_part, 'replayed', false));
end
$function$;
revoke execute on function public.take_invoice_payment_v1(uuid, uuid, integer, text, date, text, uuid) from public, anon;
grant execute on function public.take_invoice_payment_v1(uuid, uuid, integer, text, date, text, uuid) to authenticated;
comment on function public.take_invoice_payment_v1(uuid, uuid, integer, text, date, text, uuid) is
  'Records a payment on an invoice: books it on its day and matches it, or leaves it waiting where a second person decides it: by a rule for payments, or on one''s own invoice. For whoever may issue invoices; one request id books one payment.';

-- ── the owner's own request ───────────────────────────────────────────────
-- The text of a function with one passage replaced, or null when the passage is not there exactly once.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.respond_to_event(uuid, boolean)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$         or (not v_subject_decides and v_pool_size = 0))$o$,
    $n$         or (not v_subject_decides and v_pool_size = 0)
         -- "Owner may validate their own": what the owner asked about themselves is theirs to decide, also while somebody
         -- else could. An assistant acting for them, and a rule that asks one person after another, stay as they were.
         or (v_caller.is_owner and v_caller.id = v_event.actor_member_id
             and coalesce(v_policy.owner_may_self_validate, false) and not coalesce(v_policy.sequential, false)
             and not public.mcp_is_delegated()))$n$);
  if v_def is null then
    raise exception 'an anchor of respond_to_event is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;
revoke execute on function public.respond_to_event(uuid, boolean) from public, anon;
grant execute on function public.respond_to_event(uuid, boolean) to authenticated;

-- What waits for the signed-in person counts exactly what the function above takes from them.
do $patch$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.my_waiting_v1()'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$                    -- the owner decides what they did to somebody else where the rule of the business lets them
                    or (me.is_owner and e.actor_member_id = me.id and e.subject_member_id <> me.id
                        and coalesce((select vp.owner_may_self_validate
$o$,
    $n$                    -- the owner decides their own where the rule of the business lets them; what is about themselves not
                    -- where the rule asks one person after another, and never through an assistant
                    or (me.is_owner and e.actor_member_id = me.id
                        and coalesce((select vp.owner_may_self_validate
                                         and (e.subject_member_id <> me.id
                                              or (not coalesce(vp.sequential, false) and not public.mcp_is_delegated()))
$n$);
  if v_def is null then
    raise exception 'an anchor of my_waiting_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;
revoke execute on function public.my_waiting_v1() from public, anon;
grant execute on function public.my_waiting_v1() to authenticated;

-- ── the statement after a write-off ───────────────────────────────────────
-- What of a credit note its invoice used up, once the rest of that invoice was written off before p_cutoff: the invoice
-- takes its credit notes first, the oldest first, and only what they have beyond it is still a credit. 0 for any other.
create or replace function public.credit_note_used_up_cents(p_credit_note_id uuid, p_cutoff timestamptz)
returns bigint language sql stable security definer set search_path to 'public' as $function$
  with credited as (
    select o.id, o.workspace_id, o.currency, greatest(o.total_cents - m.paid_cents, 0)::bigint as unpaid
      from public.invoices n
      join public.invoices o on o.id = n.credit_of_invoice_id
      -- asked first: only few invoices are written off, and reading the past of a customer's matches is work
      join public.invoice_matches w on w.invoice_id = o.id and w.writeoff_at < p_cutoff
      cross join lateral public.invoice_member_matches_at(o.workspace_id, o.member_id, p_cutoff) m
     where m.invoice_id = o.id and m.status = 'confirmed' and m.writeoff_at < p_cutoff and n.id = p_credit_note_id and n.total_cents < 0
  ), notes as (
    -- the credit notes of that invoice that counted at p_cutoff, each with what was not paid back on it
    select c.id, c.issued_at, d.unpaid,
           greatest(-c.total_cents - case when r.invoice_id is null then 0 when r.resolution = 'refunded' then abs(r.paid_cents)
                                          else -c.total_cents end, 0)::bigint as open_cents
      from credited d
      join public.invoices c on c.workspace_id = d.workspace_id and c.credit_of_invoice_id = d.id and c.currency = d.currency
       and c.total_cents < 0 and c.issued_at < p_cutoff and (c.voided_at is null or c.voided_at >= p_cutoff)
       and not exists (select 1 from public.invoices s where s.id = c.settled_by_invoice_id and s.issued_at < p_cutoff)
      left join public.invoice_matches r on r.invoice_id = c.id and r.status = 'confirmed' and r.matched_at < p_cutoff
  )
  select coalesce((
    select least(n.open_cents, greatest(n.unpaid - coalesce((select sum(o.open_cents) from notes o
                                                              where (o.issued_at, o.id) < (n.issued_at, n.id)), 0), 0))
      from notes n where n.id = p_credit_note_id), 0)::bigint;
$function$;
revoke execute on function public.credit_note_used_up_cents(uuid, timestamptz) from public, anon, authenticated;
comment on function public.credit_note_used_up_cents(uuid, timestamptz) is
  'What of a credit note its invoice used up before the rest of that invoice was written off. Internal: it checks no permission, its callers do.';

do $patch$
declare v_def text;
begin
  -- the open items: a used up credit note is none of them
  v_def := pg_get_functiondef('public.customer_statement_items(uuid, uuid, timestamptz)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$             case
               when d.closed then 0$o$,
    $n$             -- a credit note is no credit for what its written-off invoice used up of it
             case when d.total_cents < 0 and not d.closed then public.credit_note_used_up_cents(d.id, p_cutoff) else 0 end
             + case
               when d.closed then 0$n$);
  if v_def is null then
    raise exception 'an anchor of customer_statement_items is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- the history: a write-off is told by what was given up, the invoice less the credit notes it used up
  v_def := pg_get_functiondef('public.customer_statement_moves(uuid, uuid, jsonb, jsonb, timestamptz, text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  )
  select coalesce(jsonb_agg(jsonb_build_object($o$,
    $n$  ),
  -- the credit notes used up by an invoice written off at this moment: part of its line, not a line of their own
  used_up as (
    select x.id, w.id as invoice_id, x.na - x.pa as cents
      from named x
      join public.invoices c on x.kind = 'invoice' and x.what = 'paid' and c.id = x.id and c.total_cents < 0
      join named w on w.kind = 'invoice' and w.what = 'written_off' and w.id = c.credit_of_invoice_id
  )
  select coalesce(jsonb_agg(jsonb_build_object($n$);
  v_def := pg_temp.anchor_replace(v_def, $o$n.na - n.pa)$o$,
    $n$n.na - n.pa + coalesce((select sum(u.cents) from used_up u where u.invoice_id = n.id), 0))$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$    from named n;$o$,
    $n$    from named n where not exists (select 1 from used_up u where u.id = n.id);$n$);
  if v_def is null then
    raise exception 'an anchor of customer_statement_moves is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- the check of a period follows the same credit notes: used up with the write-off, or when issued after it
  v_def := pg_get_functiondef('public.period_check_moves(uuid, timestamptz, timestamptz)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$'written_off', m.writeoff_at, -greatest(m.total - m.paid, 0) from matches m where m.total > 0$o$,
    $n$'written_off', m.writeoff_at, -greatest(m.total - m.paid, 0) from matches m where m.total > 0
    union all select u.id, 'written_off', u.at, u.cents from used_up u
    union all select u.id, u.gone, u.gone_at, -u.cents from used_up u$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  ), on_docs (id, what, at, amount) as ($o$,
    $n$  ), used_up as (
    -- the part of a credit note its written-off invoice used up; a credit note cancelled or grouped later gives it back
    select d.id, greatest(d.issued_at, m.writeoff_at) as at, case when d.voided_at is not null then 'voided' else 'grouped' end as gone,
           coalesce(d.voided_at, d.grouped_at) as gone_at,
           public.credit_note_used_up_cents(d.id, coalesce(d.voided_at, d.grouped_at, 'infinity')) as cents
      from docs d join public.invoices c on c.id = d.id join matches m on m.invoice_id = c.credit_of_invoice_id
     where d.total < 0 and m.writeoff_at is not null
  ), on_docs (id, what, at, amount) as ($n$);
  if v_def is null then
    raise exception 'an anchor of period_check_moves is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;
revoke execute on function public.customer_statement_items(uuid, uuid, timestamptz) from public, anon, authenticated;
revoke execute on function public.customer_statement_moves(uuid, uuid, jsonb, jsonb, timestamptz, text) from public, anon, authenticated;
revoke execute on function public.period_check_moves(uuid, timestamptz, timestamptz) from public, anon, authenticated;

select public.set_deskilo_schema_version(1325);
