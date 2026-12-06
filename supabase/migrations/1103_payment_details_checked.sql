-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three new functions, one trigger function, two triggers on workspaces; the assistant's plan, mcp_confirm,
-- mcp_confirm_action and mcp_execute_v1 patched at one anchor each, its outcome mapper restated: a refusal it answered
-- invalid_arguments now has its own name)
--
-- #4647 -- the bank details members are told to pay into are checked when they are written, by the same rules as
-- the app (lib/features/workspace/domain/payment_details_check.dart):
--   DKP03 an IBAN that is not of an IBAN's shape, or not its country's length
--   DKP04 an IBAN whose check digits do not match
--   DKP05 a BIC that is not 8 or 11 characters of a BIC's shape
--   DKP06 a QR-IBAN (a Swiss business) that is not Swiss or Liechtenstein with a bank number from 30000 to 31999
--   DKP07 a bank code that is not the shape of the country's scheme (sort code, routing number, transit number)
--   DKP08 a PayPal handle with a space
-- Only the fields a write changes are checked: a value stored before this check never blocks another field's change,
-- nor any other change of the business. The assistant's plan checks the fields it is given by the same rules before
-- anyone is asked to confirm, and answers each with its own name (validation_error: iban_check_digits, ...).

-- The banking scheme of a country on the business day [p_on], from the country catalogue (#711); an unknown country
-- banks by IBAN.
create or replace function public.banking_scheme_of(p_country text, p_on date)
returns text
language sql
stable
set search_path = public
as $fn$
  select coalesce((
    select t.value->>'banking_scheme' from public.tax_reference t
     where t.domain = 'country' and t.key = 'catalogue' and t.country = upper(coalesce(p_country, ''))
       and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on)
     order by t.valid_from desc limit 1), 'sepa');
$fn$;
revoke execute on function public.banking_scheme_of(text, date) from public, anon;
grant execute on function public.banking_scheme_of(text, date) to authenticated;

-- The first problem of payment instructions [p] for a business banking by [p_scheme], or null. Empty fields are not
-- problems: every field is optional.
create or replace function public.payment_detail_problem(p jsonb, p_scheme text)
returns text
language plpgsql
immutable
set search_path = public
as $fn$
declare
  v_iban text := upper(regexp_replace(coalesce(p->>'iban', ''), '[\s-]', '', 'g'));
  v_qr text := upper(regexp_replace(coalesce(p->>'qr_iban', ''), '[\s-]', '', 'g'));
  v_bic text := upper(regexp_replace(coalesce(p->>'bic', ''), '[\s-]', '', 'g'));
  v_code text := upper(regexp_replace(coalesce(p->>'bank_code', ''), '[\s-]', '', 'g'));
  v_lengths constant jsonb := '{"AD":24,"AT":20,"BE":16,"BG":22,"CH":21,"CY":28,"CZ":24,"DE":22,"DK":18,"EE":20,
    "ES":24,"FI":18,"FR":27,"GB":22,"GR":27,"HR":21,"HU":28,"IE":22,"IS":26,"IT":27,"LI":21,"LT":20,"LU":20,
    "LV":21,"MC":27,"MT":31,"NL":18,"NO":15,"PL":28,"PT":25,"RO":24,"SE":24,"SI":19,"SK":24,"SM":27}';
  v_check text;
  v_sum int := 0;
  i int;
begin
  foreach v_check in array array['iban', 'qr_iban'] loop
    if v_check = 'qr_iban' and p_scheme is distinct from 'ch' then continue; end if;
    declare
      v text := case v_check when 'iban' then v_iban else v_qr end;
      v_result text;
    begin
      if v = '' then continue; end if;
      v_result := public.supplier_iban_check(v);
      if v_result = 'format' or (v_lengths ? left(v, 2) and length(v) <> (v_lengths->>left(v, 2))::int) then
        return 'iban_shape';
      end if;
      if v_result = 'checksum' then return 'iban_check_digits'; end if;
      if v_check = 'qr_iban'
         and not (left(v, 2) in ('CH', 'LI') and substr(v, 5, 5) ~ '^[0-9]{5}$' and substr(v, 5, 5)::int between 30000 and 31999) then
        return 'qr_iban_range';
      end if;
    end;
  end loop;
  if v_bic <> '' and v_bic !~ '^[A-Z]{4}[A-Z]{2}[A-Z0-9]{2}([A-Z0-9]{3})?$' then return 'bic_shape'; end if;
  if v_code <> '' then
    if p_scheme = 'uk' and v_code !~ '^[0-9]{6}$' then return 'bank_code_shape'; end if;
    if p_scheme = 'ca' and v_code !~ '^[0-9]{8}$' then return 'bank_code_shape'; end if;
    if p_scheme = 'us' then
      if v_code !~ '^[0-9]{9}$' then return 'bank_code_shape'; end if;
      for i in 1 .. 9 loop
        v_sum := v_sum + (array[3, 7, 1, 3, 7, 1, 3, 7, 1])[i] * substr(v_code, i, 1)::int;
      end loop;
      if v_sum % 10 <> 0 then return 'bank_code_shape'; end if;
    end if;
  end if;
  if btrim(coalesce(p->>'paypal_me', '')) ~ '\s' then return 'paypal_space'; end if;
  return null;
end;
$fn$;
revoke execute on function public.payment_detail_problem(jsonb, text) from public, anon;
grant execute on function public.payment_detail_problem(jsonb, text) to authenticated;

-- The refusal of [p]'s first problem by its code; nothing when all is right.
create or replace function public.payment_details_refuse(p jsonb, p_scheme text)
returns void
language plpgsql
immutable
set search_path = public
as $fn$
declare
  v_problem text := public.payment_detail_problem(p, p_scheme);
begin
  if v_problem = 'iban_shape' then
    raise exception 'this is not an IBAN of its country''s shape' using errcode = 'DKP03';
  elsif v_problem = 'iban_check_digits' then
    raise exception 'the check digits of this IBAN do not match' using errcode = 'DKP04';
  elsif v_problem = 'bic_shape' then
    raise exception 'this is not a BIC' using errcode = 'DKP05';
  elsif v_problem = 'qr_iban_range' then
    raise exception 'this IBAN is not a QR-IBAN' using errcode = 'DKP06';
  elsif v_problem = 'bank_code_shape' then
    raise exception 'this is not a bank code of the country' using errcode = 'DKP07';
  elsif v_problem = 'paypal_space' then
    raise exception 'a PayPal handle has no spaces' using errcode = 'DKP08';
  end if;
end;
$fn$;
revoke execute on function public.payment_details_refuse(jsonb, text) from public, anon;
grant execute on function public.payment_details_refuse(jsonb, text) to authenticated;

-- The guard: the fields of payment_instructions this write changes, checked.
create or replace function public.workspaces_payment_details_checked()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_old jsonb := case when tg_op = 'UPDATE' then coalesce(old.payment_instructions, '{}'::jsonb) else '{}'::jsonb end;
  v_changed jsonb;
begin
  select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) into v_changed
    from jsonb_each(coalesce(new.payment_instructions, '{}'::jsonb)) e
   where e.value is distinct from v_old->e.key;
  perform public.payment_details_refuse(v_changed, public.banking_scheme_of(new.country_code, public.workspace_today(new.id)));
  return new;
end;
$fn$;
revoke execute on function public.workspaces_payment_details_checked() from public, anon;

drop trigger if exists workspaces_payment_details_checked_update on public.workspaces;
create trigger workspaces_payment_details_checked_update
  before update of payment_instructions on public.workspaces
  for each row when (old.payment_instructions is distinct from new.payment_instructions)
  execute function public.workspaces_payment_details_checked();

drop trigger if exists workspaces_payment_details_checked_insert on public.workspaces;
create trigger workspaces_payment_details_checked_insert
  before insert on public.workspaces
  for each row when (new.payment_instructions is not null)
  execute function public.workspaces_payment_details_checked();

-- The assistant's plan: the fields it is given, by the same rules, before its own checks.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) = 0 then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.payment_instructions_plan(uuid, jsonb)'::regprocedure);
  v_new text;
begin
  v_new := pg_temp.anchor_replace(v_def, $o$  v_new := v_now;
$o$, $n$  v_new := v_now;
  -- #4647 -- the fields given, by the rules of the app and of the guard, each refused by its own code
  perform public.payment_details_refuse(
    (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(p_args) e
      where e.key in ('iban', 'bic', 'bank_code', 'qr_iban') and jsonb_typeof(e.value) = 'string'),
    public.banking_scheme_of((select w.country_code from public.workspaces w where w.id = p_workspace_id),
      public.workspace_today(p_workspace_id)));
$n$);
  if v_new is null then
    raise exception 'payment_instructions_plan: anchor not found';
  end if;
  execute v_new;
end
$patch$;

-- The assistant's dispatcher answers the six codes: before anyone is asked (mcp_confirm), a confirmation whose
-- arguments are now refused has changed (mcp_confirm_action), and the run itself (mcp_execute_v1).
do $patch$
declare
  v_def text;
  v_new text;
begin
  v_def := pg_get_functiondef('public.mcp_confirm(public.mcp_call_context, uuid, text, jsonb)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def, $o$    when invalid_parameter_value or invalid_text_representation then
      return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
        'validation_error', null, 'invalid_arguments'));$o$, $n$    -- #4647 -- a payment detail refused by its name
    when sqlstate 'DKP03' or sqlstate 'DKP04' or sqlstate 'DKP05' or sqlstate 'DKP06' or sqlstate 'DKP07' or sqlstate 'DKP08' then
      return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
        'validation_error', null, public.mcp_outcome_of(sqlstate, sqlerrm)->>'code'));
    when invalid_parameter_value or invalid_text_representation then
      return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
        'validation_error', null, 'invalid_arguments'));$n$);
  if v_new is null then raise exception 'mcp_confirm: anchor not found'; end if;
  execute v_new;

  v_def := pg_get_functiondef('public.mcp_confirm_action(uuid, boolean)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def, $o$                 or invalid_text_representation then
    v_target := null;$o$, $n$                 or invalid_text_representation
                 or sqlstate 'DKP03' or sqlstate 'DKP04' or sqlstate 'DKP05' or sqlstate 'DKP06' or sqlstate 'DKP07' or sqlstate 'DKP08' then
    v_target := null;$n$);
  if v_new is null then raise exception 'mcp_confirm_action: anchor not found'; end if;
  execute v_new;

  v_def := pg_get_functiondef('public.mcp_execute_v1(uuid, uuid, text, jsonb, uuid)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def, $o$      or sqlstate 'DKN01' then$o$, $n$      or sqlstate 'DKN01'
      -- #4647: a payment detail refusal carries its code (1103).
      or sqlstate 'DKP03' or sqlstate 'DKP04' or sqlstate 'DKP05' or sqlstate 'DKP06' or sqlstate 'DKP07' or sqlstate 'DKP08' then$n$);
  if v_new is null then raise exception 'mcp_execute_v1: anchor not found'; end if;
  execute v_new;
end
$patch$;

-- What the assistant is answered: each payment detail refusal by its name.
-- restates 0745
create or replace function public.mcp_outcome_of(p_sqlstate text, p_message text)
 returns jsonb
 language sql
 immutable
 set search_path to 'public'
as $function$
  select case
    when p_sqlstate = '22023' and p_message ilike '%not in this workspace%'
      then public.mcp_outcome('not_found', null, 'not_found')
    when p_sqlstate in ('22023', '22P02', '22007', '22008')
      then public.mcp_outcome('validation_error', null, 'invalid_arguments')
    -- #4647
    when p_sqlstate in ('DKP03', 'DKP04', 'DKP05', 'DKP06', 'DKP07', 'DKP08')
      then public.mcp_outcome('validation_error', null, case p_sqlstate
        when 'DKP03' then 'iban_shape' when 'DKP04' then 'iban_check_digits' when 'DKP05' then 'bic_shape'
        when 'DKP06' then 'qr_iban_range' when 'DKP07' then 'bank_code_shape' else 'paypal_space' end)
    else public.mcp_outcome('conflict',
           jsonb_build_object('reason', case when p_sqlstate = 'P0001' or p_sqlstate like 'DKK%'
      or p_sqlstate in ('DKI01', 'DKI03', 'DKI04', 'DKI05', 'DKI06', 'DKI07', 'DKD01', 'DKN01') then left(p_message, 200) end), 'refused')
  end;
$function$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1103);
