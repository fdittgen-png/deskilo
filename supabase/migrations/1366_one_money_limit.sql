-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the same answers with the same codes; an app of the last release shows what the server decides)
--
-- One reading of a limit in money. The two limits of a purchase stand in the settings as whole units of the business's
-- currency. An amount in another currency is compared at the exchange rate recorded with its document, with the decimals
-- of both currencies, when another person than the one who decides or pays recorded that rate. Otherwise nothing says
-- how large it is: another person decides, or pays, while there is one.

-- ── the helpers: nobody calls them but the functions below ──────────────────────────────────────────────────────────

-- The setting p_key of the business, kept in whole units, in the smallest unit of its currency; 0 stays 0.
create or replace function public.workspace_limit_minor(p_workspace_id uuid, p_key text)
returns bigint language sql stable security definer set search_path to 'public' as $function$
  select coalesce((public.setting_value(w.id, p_key) #>> '{}')::bigint, 0)
         * power(10::numeric, public.currency_minor_digits(w.currency_code))::bigint
    from public.workspaces w where w.id = p_workspace_id;
$function$;
revoke execute on function public.workspace_limit_minor(uuid, text) from public, anon, authenticated;

-- p_amount_cents of the currency p_from in the smallest unit of p_to at p_rate, rounded as an entry of the books is. An
-- amount too large to be kept counts as the largest one that can be; without a rate there is no amount.
create or replace function public.money_at_rate(p_amount_cents bigint, p_from text, p_to text, p_rate numeric)
returns bigint language sql stable set search_path to 'public' as $function$
  -- asked first, because the smaller of nothing and a number is that number
  select case when p_amount_cents is not null and p_rate is not null then
    least(round(p_amount_cents * p_rate
                * power(10::numeric, public.currency_minor_digits(p_to) - public.currency_minor_digits(p_from))),
          9223372036854775807)::bigint end;
$function$;
revoke execute on function public.money_at_rate(bigint, text, text, numeric) from public, anon, authenticated;

-- Whether the rate p_rate counts when the member p_member_id is measured by a limit: another member recorded it. The one
-- place that says so; a rate nobody known recorded does not count.
create or replace function public.rate_counts_for_limit(p_rate public.document_exchange_rates, p_member_id uuid)
returns boolean language sql immutable set search_path to 'public' as $function$
  select coalesce(p_rate.recorded_by_member_id <> p_member_id, false);
$function$;
revoke execute on function public.rate_counts_for_limit(public.document_exchange_rates, uuid) from public, anon, authenticated;

-- An amount of the document p_purchase_id in the currency of its business, as a limit measures the member p_member_id by
-- it: itself when the currencies are the same, otherwise at the rate another member recorded; null when there is none.
-- The books, the tax and the lists do not ask here: they use the recorded rate whoever wrote it.
create or replace function public.purchase_amount_functional(p_purchase_id uuid, p_amount_cents bigint, p_member_id uuid)
returns bigint language sql stable security definer set search_path to 'public' as $function$
  select case when d.currency = w.currency_code then p_amount_cents
              else public.money_at_rate(p_amount_cents, d.currency, w.currency_code, x.rate) end
    from public.purchase_documents d
    join public.workspaces w on w.id = d.workspace_id
    left join public.document_exchange_rates x
      on x.workspace_id = d.workspace_id and x.document_kind = 'purchase' and x.document_id = d.id
     and x.currency = d.currency and x.functional_currency = w.currency_code
     and public.rate_counts_for_limit(x, p_member_id)
   where d.id = p_purchase_id;
$function$;
revoke execute on function public.purchase_amount_functional(uuid, bigint, uuid) from public, anon, authenticated;

-- What the document comes to with its tax, measured in the same way.
create or replace function public.purchase_gross_functional(p_purchase_id uuid, p_member_id uuid)
returns bigint language sql stable security definer set search_path to 'public' as $function$
  select public.purchase_amount_functional(p_purchase_id,
    (select coalesce(sum(l.gross_cents), 0)::bigint from public.purchase_lines l where l.purchase_id = p_purchase_id), p_member_id);
$function$;
revoke execute on function public.purchase_gross_functional(uuid, uuid) from public, anon, authenticated;

-- The smallest amount in the currency of the document p_purchase_id that is no longer below what the member
-- p_member_id decides alone; 0 when nothing is, because the limit is 0 or the document has no rate that counts for them.
create or replace function public.purchase_own_limit_in_document(p_purchase_id uuid, p_member_id uuid)
returns bigint language sql stable security definer set search_path to 'public' as $function$
  select case
      when d.currency = w.currency_code or m.minor = 0 then m.minor
      when x.rate is null then 0
      -- the division is cut after some decimals, so the amount found and the one before it are asked again; an app
      -- counts exactly up to the number at the end
      else least(case when round(c.cents * f.factor) < m.minor then c.cents + 1
                      when round((c.cents - 1) * f.factor) >= m.minor then c.cents - 1
                      else c.cents end, 9007199254740991)::bigint end
    from public.purchase_documents d
    join public.workspaces w on w.id = d.workspace_id
    cross join lateral (select public.workspace_limit_minor(d.workspace_id, 'purchase.single_approval_below_units') as minor) m
    left join public.document_exchange_rates x
      on x.workspace_id = d.workspace_id and x.document_kind = 'purchase' and x.document_id = d.id
     and x.currency = d.currency and x.functional_currency = w.currency_code
     and public.rate_counts_for_limit(x, p_member_id)
    cross join lateral (select x.rate * power(10::numeric, public.currency_minor_digits(w.currency_code)
                                                           - public.currency_minor_digits(d.currency)) as factor) f
    -- an amount is rounded, so it reaches the limit half a smallest unit before it
    cross join lateral (select ceil((m.minor - 0.5) / f.factor) as cents) c
   where d.id = p_purchase_id;
$function$;
revoke execute on function public.purchase_own_limit_in_document(uuid, uuid) from public, anon, authenticated;

-- Whether the payable p_ob is so large that the business wants another person to pay it than p_member_id, who approved
-- it. The limit 0 switches the rule off; a payable whose amount is not known counts as large.
create or replace function public.purchase_needs_other_payer(p_ob public.purchase_obligations, p_member_id uuid)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select m.minor > 0
         and coalesce(public.purchase_amount_functional(p_ob.purchase_id, p_ob.amount_cents, p_member_id) >= m.minor, true)
    from (select public.workspace_limit_minor(p_ob.workspace_id, 'purchase.payment_checker_from_units') as minor) m;
$function$;
revoke execute on function public.purchase_needs_other_payer(public.purchase_obligations, uuid) from public, anon, authenticated;

-- ── the rule on one's own ───────────────────────────────────────────────────────────────────────────────────────────

-- Why p_member_id may decide what is their own, or null when somebody else does. p_gross_minor is in the currency of the
-- business, converted by whoever asks; null when nothing says how large it is, and then the limit does not help.
CREATE OR REPLACE FUNCTION public.may_decide_own(p_workspace_id uuid, p_permission text, p_member_id uuid, p_gross_minor bigint DEFAULT NULL::bigint, p_currency text DEFAULT NULL::text, p_also text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated()
     or not exists (select 1 from public.members m
                     where m.id = p_member_id and m.workspace_id = p_workspace_id and m.status = 'active')
     or not public.member_has_permission(p_member_id, p_permission)
     or (p_also is not null and not public.member_has_permission(p_member_id, p_also)) then
    return null;
  end if;
  if not exists (select 1 from public.decision_holders(p_workspace_id, p_permission, p_member_id, p_also)) then
    return 'sole';
  end if;
  -- an amount said to be in another currency was not converted, so it is not compared
  if (p_currency is null or p_currency = (select w.currency_code from public.workspaces w where w.id = p_workspace_id))
     and p_gross_minor < public.workspace_limit_minor(p_workspace_id, 'purchase.single_approval_below_units') then
    return 'limit';
  end if;
  -- somebody else would decide it live; where one only ever practised, the owner takes that second decision too
  if public.practises_alone(p_workspace_id)
     and exists (select 1 from public.members m where m.id = p_member_id and m.is_owner) then
    return 'test_side';
  end if;
  return null;
end;
$function$;

-- The bills that wait for a decision p_member_id may take. The rate of a bill is read with the bill.
CREATE OR REPLACE FUNCTION public.purchase_approval_eligible(p_workspace_id uuid, p_member_id uuid)
 RETURNS TABLE(id uuid, created_datetime timestamp with time zone, revision integer, can_approve boolean, can_reject boolean, gross_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- whether the member may decide any bill of their own, being the only one who can or the owner on the test side, is
  -- asked once, not for every bill of theirs: without an amount the limit of the business is no answer
  with alone as materialized (
    select public.may_decide_own(p_workspace_id, 'approveExpenses', p_member_id) is not null as any_amount)
  select d.id, d.created_datetime, d.revision, rule.may_approve, not maker.is_maker or alone.any_amount, totals.gross_cents
    from alone
    cross join public.purchase_documents d
    join public.workspaces w on w.id = d.workspace_id
    left join public.document_exchange_rates x
      on x.workspace_id = d.workspace_id and x.document_kind = 'purchase' and x.document_id = d.id
     and x.currency = d.currency and x.functional_currency = w.currency_code
     and public.rate_counts_for_limit(x, p_member_id)
    cross join lateral (select coalesce(sum(l.gross_cents), 0)::bigint as gross_cents
                          from public.purchase_lines l where l.purchase_id = d.id) totals
    cross join lateral (select coalesce(d.submitter_member_id = p_member_id, false)
                               or coalesce(d.submitted_by_member_id = p_member_id, false) as is_maker) maker
    cross join lateral (select case when not maker.is_maker or alone.any_amount then true
                                    when d.currency <> w.currency_code and x.rate is null then false
                                    else public.may_decide_own(p_workspace_id, 'approveExpenses', p_member_id,
                                      case when d.currency = w.currency_code then totals.gross_cents
                                           else public.money_at_rate(totals.gross_cents, d.currency, w.currency_code, x.rate)
                                      end) is not null end as may_approve) rule
   where d.workspace_id = p_workspace_id and d.kind = 'bill' and d.state = 'pending' and rule.may_approve
$function$;

-- ── the callers: each passes the amount in the currency of the business ─────────────────────────────────────────────

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $do$
declare
  v_def text;
  p record;
begin
  for p in select * from (values
    (1, 'public.decide_purchase_v1(uuid, uuid, integer, boolean, text, uuid)',
     $o$case when p_approve then v_gross end);$o$,
     $n$case when p_approve then public.purchase_gross_functional(d.id, v_me) end);$n$),
    (2, 'public.purchase_decision_state_v1(uuid, uuid)',
     $o$    select coalesce(sum(l.gross_cents), 0)::bigint into v_gross from public.purchase_lines l where l.purchase_id = d.id;
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, v_gross,
      case when d.kind = 'credit_note' then d.currency end); -- each as the function that decides it asks$o$,
     $n$    v_gross := public.purchase_gross_functional(d.id, v_me);
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, v_gross);$n$),
    (3, 'public.purchase_decision_state_v1(uuid, uuid)',
     $o$                       -- the limit would not help a credit note in another currency
                       and (d.kind = 'bill' or d.currency = (select w.currency_code from public.workspaces w where w.id = p_workspace_id)),$o$,
     $n$                       -- the limit does not help an amount nobody can measure
                       and v_gross is not null,$n$),
    (4, 'public.purchase_obligation_own(public.purchase_obligations)',
     $o$v_amount := p_ob.amount_cents; -- the whole claim$o$,
     $n$v_amount := public.purchase_amount_functional(p_ob.purchase_id, p_ob.amount_cents, v_me); -- the whole claim$n$),
    (5, 'public.purchase_obligation_own(public.purchase_obligations)',
     $o$    select coalesce(sum(l.gross_cents), 0)::bigint into v_amount
      from public.purchase_lines l where l.purchase_id = p_ob.purchase_id;$o$,
     $n$    v_amount := public.purchase_gross_functional(p_ob.purchase_id, v_me);$n$),
    (6, 'public.purchase_obligation_own(public.purchase_obligations)',
     $o$    v_checked := coalesce((public.setting_value(p_ob.workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint, 0);
    if v_checked = 0
       or p_ob.amount_cents < v_checked * power(10, public.currency_minor_digits(
            (select w.currency_code from public.workspaces w where w.id = p_ob.workspace_id)))::bigint
$o$,
     $n$    if not public.purchase_needs_other_payer(p_ob, v_me)
$n$),
    (7, 'public.purchase_obligation_own(public.purchase_obligations)',
     $o$  v_checked bigint;
$o$,
     $n$$n$),
    (8, 'public.purchase_obligation_own(public.purchase_obligations)',
     $o$v_me, v_amount, p_ob.currency);$o$,
     $n$v_me, v_amount);$n$),
    (9, 'public.purchase_obligation_own(public.purchase_obligations)',
     $o$v_me, v_amount, p_ob.currency, 'issueInvoices')$o$,
     $n$v_me, v_amount, p_also => 'issueInvoices')$n$),
    (10, 'public.apply_supplier_credit_note_v1(uuid, uuid, integer, uuid)',
     $o$v_me, v_amount, d.currency);$o$,
     $n$v_me, public.purchase_amount_functional(d.id, v_amount, v_me));$n$),
    (11, 'public.offset_member_claim_v1(uuid, uuid, uuid, bigint, integer, uuid, text)',
     $o$v_me, o.amount_cents, o.currency, 'issueInvoices');$o$,
     $n$v_me,
      public.purchase_amount_functional(o.purchase_id, o.amount_cents, v_me), p_also => 'issueInvoices');$n$),
    (12, 'public.qualify_purchase_tax_v1(uuid, uuid, uuid, jsonb, date)',
     $o$v_me, v_gross, d.currency);$o$,
     $n$v_me, public.purchase_amount_functional(d.id, v_gross, v_me));$n$),
    (13, 'public.record_member_reimbursement_v1(uuid, uuid, bigint, integer, uuid, date, text, text)',
     $o$v_me, o.amount_cents, o.currency);$o$,
     $n$v_me, public.purchase_amount_functional(o.purchase_id, o.amount_cents, v_me));$n$),
    (14, 'public.reverse_purchase_allocation_v1(uuid, uuid, integer, text, uuid)',
     $o$v_me, o.amount_cents, o.currency);$o$,
     $n$v_me, public.purchase_amount_functional(o.purchase_id, o.amount_cents, v_me));$n$),
    (15, 'public.release_purchase_hold_v1(uuid, uuid, integer, text, uuid)',
     $o$v_me, v_gross, d.currency);$o$,
     $n$v_me, public.purchase_amount_functional(d.id, v_gross, v_me));$n$),
    (16, 'public.record_supplier_payment_v1(uuid, uuid, bigint, integer, uuid, date, text, text)',
     $o$  if coalesce((public.setting_value(p_workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint, 0) > 0
     and o.amount_cents >= (public.setting_value(p_workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint * power(10, public.currency_minor_digits((select w.currency_code from public.workspaces w where w.id = p_workspace_id)))::bigint
$o$,
     $n$  if public.purchase_needs_other_payer(o, v_me)
$n$),
    (17, 'public.use_supplier_credit_v1(uuid, uuid, uuid, integer, bigint, uuid)',
     $o$  v_units := coalesce((public.setting_value(p_workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint, 0);
  if v_units > 0
     and o.amount_cents >= v_units * power(10, public.currency_minor_digits((select w.currency_code from public.workspaces w where w.id = p_workspace_id)))::bigint
$o$,
     $n$  if public.purchase_needs_other_payer(o, v_me)
$n$),
    (18, 'public.use_supplier_credit_v1(uuid, uuid, uuid, integer, bigint, uuid)',
     $o$  v_units bigint;
$o$,
     $n$$n$),
    (19, 'public.purchase_detail_v1(uuid, uuid)',
     $o$        'below_cents', case when d.currency = (select w.currency_code from public.workspaces w where w.id = p_workspace_id)
                            then public.purchase_own_limit_units(p_workspace_id) * power(10, public.currency_minor_digits(d.currency))::bigint
                            else 0 end)$o$,
     $n$        'below_cents', public.purchase_own_limit_in_document(d.id, v_me))$n$),
    -- the recorder of a rate goes with its value: a draft saved with the rate it has keeps both, and a credit note at the
    -- rate of its bill has the recorder of that rate
    (20, 'public.purchase_exchange_rate_write(uuid, uuid, uuid, jsonb)',
     $o$  v_row public.document_exchange_rates;
$o$,
     $n$  v_row public.document_exchange_rates;
  v_recorder uuid;
$n$),
    (21, 'public.purchase_exchange_rate_write(uuid, uuid, uuid, jsonb)',
     $o$  insert into public.document_exchange_rates
    (workspace_id,$o$,
     $n$  if (v_row.currency, v_row.functional_currency, v_row.rate, v_row.rate_date, v_row.source)
     = (v_doc.currency, v_space, v_rate, v_day, v_source) then
    return v_row;
  end if;
  select x.recorded_by_member_id into v_recorder from public.document_exchange_rates x
   where x.workspace_id = p_workspace_id and x.document_kind = 'purchase' and x.document_id = v_doc.original_document_id
     and (x.currency, x.functional_currency, x.rate, x.rate_date, x.source) = (v_doc.currency, v_space, v_rate, v_day, v_source);
  if not found then v_recorder := p_member_id; end if;
  insert into public.document_exchange_rates
    (workspace_id,$n$),
    (22, 'public.purchase_exchange_rate_write(uuid, uuid, uuid, jsonb)',
     $o$v_rate, v_day, v_source, p_member_id)$o$,
     $n$v_rate, v_day, v_source, v_recorder)$n$),
    -- who calls the command states the rate, also when it is the one already there
    (23, 'public.record_purchase_exchange_rate_v1(uuid, uuid, numeric, date, text)',
     $o$  return jsonb_build_object($o$,
     $n$  update public.document_exchange_rates set recorded_by_member_id = v_me
   where id = v_row.id and recorded_by_member_id is distinct from v_me;
  return jsonb_build_object($n$)
    ) x(step, func, old, new) order by x.step
  loop
    v_def := pg_temp.anchor_replace(pg_get_functiondef(p.func::regprocedure), p.old, p.new);
    if v_def is null then raise exception '%: the text of step % is not where it was', p.func, p.step using errcode = 'DKG07'; end if;
    execute v_def;
  end loop;
end;
$do$;

select public.set_deskilo_schema_version(1366);
