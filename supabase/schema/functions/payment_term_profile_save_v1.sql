-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_term_profile_save_v1(p_workspace_id uuid, p_request_id uuid, p_profile jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.payment_term_profiles;
  v_label text;
  v_order int;
  v_days int;
  v_eom boolean;
  v_pct numeric;
  v_pct_days int;
  v_rate numeric;
  v_indemnity int;
  v_default boolean;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'paymentTermProfiles', 'not allowed to maintain the payment terms', 'the payment-term profiles are off');
  if p_profile is null or jsonb_typeof(p_profile) <> 'object' then
    raise exception 'a payment-term profile is an object' using errcode = 'DKX03', detail = 'profile_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_profile::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'payment_term_profile_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_profile ->> 'id', '') is not null then
    select * into v_row from public.payment_term_profiles where id = (p_profile ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'payment_term_profile_unknown' using errcode = 'DKX03', detail = 'profile_unknown';
    end if;
  end if;
  begin
    v_label := case when p_profile ? 'label' then btrim(coalesce(p_profile ->> 'label', '')) else coalesce(v_row.label, '') end;
    v_order := coalesce((p_profile ->> 'sort_order')::int, v_row.sort_order, 1000);
    v_days := case when p_profile ? 'due_days' then (p_profile ->> 'due_days')::int else coalesce(v_row.due_days, 30) end;
    v_eom := case when p_profile ? 'end_of_month' then coalesce((p_profile ->> 'end_of_month')::boolean, false) else coalesce(v_row.end_of_month, false) end;
    v_pct := case when p_profile ? 'discount_percent' then nullif(p_profile ->> 'discount_percent', '')::numeric else v_row.discount_percent end;
    v_pct_days := case when p_profile ? 'discount_days' then nullif(p_profile ->> 'discount_days', '')::int else v_row.discount_days end;
    v_rate := case when p_profile ? 'late_penalty_rate' then nullif(p_profile ->> 'late_penalty_rate', '')::numeric else v_row.late_penalty_rate end;
    v_indemnity := case when p_profile ? 'recovery_indemnity_minor' then nullif(p_profile ->> 'recovery_indemnity_minor', '')::int else v_row.recovery_indemnity_minor end;
    v_default := case when p_profile ? 'is_default' then coalesce((p_profile ->> 'is_default')::boolean, false) else coalesce(v_row.is_default, false) end;
  exception when invalid_text_representation or numeric_value_out_of_range then
    raise exception 'a value of the payment-term profile is not a number' using errcode = 'DKX03', detail = 'profile_malformed';
  end;
  if char_length(v_label) > 80 then
    raise exception 'the name of a payment-term profile is at most 80 characters' using errcode = 'DKX03', detail = 'label_too_long';
  end if;
  if v_label = '' and not coalesce(v_row.built_in, false) then
    raise exception 'a payment-term profile has a name' using errcode = 'DKX03', detail = 'label_required';
  end if;
  if v_days is null or v_days not between 0 and 365 or v_pct_days is not null and v_pct_days not between 0 and 365 then
    raise exception 'a term is between 0 and 365 days' using errcode = 'DKX03', detail = 'days_invalid';
  end if;
  if (v_pct is null) <> (v_pct_days is null) or v_pct is not null and (v_pct <= 0 or v_pct >= 100) then
    raise exception 'a discount has a percent and its days, or neither' using errcode = 'DKX03', detail = 'discount_invalid';
  end if;
  if v_rate is not null and v_rate not between 0 and 100 or v_indemnity is not null and v_indemnity not between 0 and 100000000 then
    raise exception 'a penalty or an indemnity is not negative' using errcode = 'DKX03', detail = 'penalty_invalid';
  end if;
  if v_default and v_row.retired_at is not null then
    raise exception 'a retired profile is not the default' using errcode = 'DKX03', detail = 'default_retired';
  end if;
  if v_label <> '' and exists (
       select 1 from public.payment_term_profiles p
        where p.workspace_id = p_workspace_id and p.retired_at is null and lower(btrim(p.label)) = lower(v_label)
          and p.id is distinct from v_row.id) then
    raise exception 'another active payment-term profile has this name' using errcode = 'DKX03', detail = 'label_taken';
  end if;
  if v_default then
    update public.payment_term_profiles set is_default = false
     where workspace_id = p_workspace_id and is_default and id is distinct from v_row.id;
  end if;
  if v_row.id is null then
    insert into public.payment_term_profiles (workspace_id, code, label, sort_order, is_default, due_days, end_of_month,
                                              discount_percent, discount_days, late_penalty_rate, recovery_indemnity_minor)
    values (p_workspace_id, 'p_' || replace(left(gen_random_uuid()::text, 8), '-', ''), v_label, v_order, v_default, v_days, v_eom,
            v_pct, v_pct_days, v_rate, v_indemnity)
    returning * into v_row;
  else
    update public.payment_term_profiles
       set label = v_label, sort_order = v_order, is_default = v_default, due_days = v_days, end_of_month = v_eom,
           discount_percent = v_pct, discount_days = v_pct_days, late_penalty_rate = v_rate, recovery_indemnity_minor = v_indemnity
     where id = v_row.id returning * into v_row;
  end if;
  v_out := public.payment_term_profile(p_workspace_id, v_row.id) || jsonb_build_object('sort_order', v_row.sort_order);
  return public.request_finish(p_workspace_id, p_request_id, 'payment_term_profile_save', v_digest, v_out);
end;
$function$
