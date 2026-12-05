-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_proven(p_device_id uuid, p_secret text, OUT terminal till_terminals, OUT reason text)
 RETURNS record
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
  if p_device_id is null or coalesce(p_secret, '') !~ '^[0-9a-fA-F]{64}$' then
    reason := 'pair_proof_invalid';
    return;
  end if;
  select * into terminal from public.till_terminals t
   where t.device_id = p_device_id
     and t.secret_hash = encode(extensions.digest(decode(lower(p_secret), 'hex'), 'sha256'), 'hex')
   order by (t.status = 'paired') desc, t.claimed_at desc
   limit 1;
  if terminal.id is null then reason := 'pair_proof_invalid';
  elsif terminal.status = 'revoked' then reason := 'device_revoked';
  elsif terminal.status <> 'paired' then reason := 'pair_pending';
  elsif not public.feature_effective(terminal.workspace_id, 'counterEmbeddedTerminal') then reason := 'feature_off';
  elsif terminal.purpose <> 'till' then reason := 'purpose_price_tag';
  end if;
end;
$function$
