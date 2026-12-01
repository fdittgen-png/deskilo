-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.protect_federation_history()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'DELETE' then
    -- Each table's fields are read only on its own branch.
    if coalesce(current_setting('deskilo.federation_retention', true), '') = 'on' then
      if tg_table_name = 'federation_inbox_receipts' then
        if old.received_at <= now() - public.federation_retention_interval() then
          return old;
        end if;
      elsif tg_table_name = 'identity_status_outbox' then
        if old.state in ('delivered', 'expired')
           and old.valid_until <= now() - public.federation_retention_interval()
           and coalesce(old.delivered_at, old.valid_until)
               <= now() - public.federation_retention_interval() then
          return old;
        end if;
      end if;
    end if;
    raise exception '% keeps its history', tg_table_name using errcode = '55000';
  end if;
  if tg_table_name = 'federation_keys' then
    if row(new.peer_installation_id, new.direction, new.purpose, new.key_id, new.vault_secret_id)
         is distinct from row(old.peer_installation_id, old.direction, old.purpose, old.key_id,
                              old.vault_secret_id)
       or (old.retired_at is not null and new.retired_at is distinct from old.retired_at) then
      raise exception 'a federation key is retired, never rewritten' using errcode = '55000';
    end if;
  elsif tg_table_name = 'identity_status_outbox' then
    if row(new.event_id, new.target_installation_id, new.issuer, new.subject, new.revision,
           new.status, new.issued_at, new.valid_until, new.body)
       is distinct from row(old.event_id, old.target_installation_id, old.issuer, old.subject,
           old.revision, old.status, old.issued_at, old.valid_until, old.body) then
      raise exception 'an issued assertion is never rewritten' using errcode = '55000';
    end if;
  elsif tg_table_name = 'federation_inbox_receipts' then
    raise exception 'a receipt is never rewritten' using errcode = '55000';
  elsif tg_table_name = 'identity_status_assertions' then
    if (new.issuer <> old.issuer or new.subject <> old.subject
        or new.revision <= old.revision or old.status = 'erased')
       and row(new.issuer, new.subject, new.revision, new.status, new.asserted_at, new.valid_until,
               new.source_installation_id, new.event_id)
           is distinct from row(old.issuer, old.subject, old.revision, old.status, old.asserted_at,
               old.valid_until, old.source_installation_id, old.event_id) then
      raise exception 'an identity status only moves forward, and erased is final'
        using errcode = '55000';
    end if;
  end if;
  return new;
end;
$function$
