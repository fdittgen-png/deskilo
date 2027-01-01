<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# A key got out, or somebody got in

For the person who runs the server. Do the five steps in this order. You need not know yet how it happened, and you need not be
sure.

"The dashboard" is that of Supabase, and `PROJECT-REF` is the reference of your project there.

## 1. Note the time, and keep what shows it

**Write down when you learned of it**: the day, the hour, who told you, what you saw. Step 4 asks for it.

**Then save the traces, before you change anything.** This takes minutes. If somebody is at work in your server right now, save the
logs and the sign-ins and go to step 2 at once.

- **The logs of Supabase**, first: dashboard, **Logs**. The free plan deletes them after one day, the Pro plan after seven.
- **The sign-ins that are open**: a new password ends them, and then they are gone from this list.
- **The decisions about the installation**: who became an administrator, which key was made, what was connected.
- **The Events of the businesses.** An owner reads those of their business in the app, under **Events**.

```sql
-- One after the other in the SQL Editor. Export each answer as CSV.
select s.*, u.email from auth.sessions s join auth.users u on u.id = s.user_id order by s.updated_at desc nulls last;
select * from public.database_authority_audit order by at desc;
select * from public.events where created_at > now() - interval '30 days' order by created_at;
```

**Then make a backup** as it is now: [Backup](OPERATIONS.md#backup). Do not write it over an older one. All this holds personal
data: treat it like a backup, and keep it until the matter is closed.

## 2. Shut it

Find what got out in the table. Renew it where the table says, **delete the old one**, and only then go on. When you do not know
which key it was, renew them all, from the top.

| What got out | What it opens | Where you renew it | What you do afterwards |
|---|---|---|---|
| **The service key**: `SUPABASE_SERVICE_ROLE_KEY`, or a key that begins with `sb_secret_` | every row and every file of every business | dashboard, **Project Settings**, **API Keys** | read "The service key" below |
| **Your access token** at Supabase: `SUPABASE_ACCESS_TOKEN` | every project of your account: its settings, its database, its functions | dashboard, your account, **Access Tokens**: delete it, make a new one | enter the new one in the secret of the same name at GitHub, and in the operator's console |
| **The password of the database**, also as part of an address such as `BACKUP_DATABASE_URL` or `BUSINESS_MOVE_DATABASE_URL` | every row of every business | dashboard, **Database**, **Settings**, **Reset database password** | enter it in the operator's console. The app and the functions do not use it and go on |
| **The secret of a job**, such as `MAINTENANCE_SECRET`: [the table of the jobs](OPERATIONS.md#the-jobs-of-the-installation) has them all | the one function it belongs to | two places, see "A secret with two places" below | look at **Jobs** under Diagnostics an hour later |
| **The secret of the notifications**: `PUSH_SHARED_SECRET` | the function that sends notifications | two places, see below; its name in the Vault is `deskilo_push_shared_secret` | send yourself a message |
| **The key for Firebase**: `FCM_SERVICE_ACCOUNT` | sending notifications to the devices | Google Cloud console, **IAM & Admin**, **Service Accounts**, **Keys**: add a key, delete the old one | enter the new one: [push-setup.md](push-setup.md) |
| **The key of the till boards**: `EMBEDDED_TILL_TOKEN_KEY` | the sign-ins of the cashiers on the boards, together with the database | [Till boards](OPERATIONS.md#till-boards-the-cashiers-key-4454) | each cashier authorizes their board again |
| **A key of a payment provider**: that of a business, or that of the whole server (`STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `PAYPAL_SECRET`, `MOLLIE_API_KEY`) | the account of the business at the provider | at the provider: make a new key, delete the old one | the owner enters it under **Online payments**; that of the server goes into the secrets of the functions. Read the refunds and payouts of the last weeks at the provider, and tell the provider |
| **The secret of this server at an accounting system or at HMRC**: `ACCOUNTING_<TARGET>_CLIENT_SECRET`, one for each system | the sign-in of this server there, for every business that sends its books to it | your developer account at that system: make a new one, delete the old one | enter it in the secrets of the functions. A business that is refused there afterwards connects again under **Accounting systems** |
| **A secret in the sign-in settings**: the password of the e-mail server, the secret for signing in with Google, Apple or Microsoft | sending e-mails in your name; the sign-in over that service | at that service | enter it in the dashboard under **Authentication**, and sign in once yourself |
| **A key of another service of a business** | its account at that service | at that service | the owner enters it again under **E-mail sending**, **Accounting systems** or **E-invoicing platform** |
| **The account of a person** | what that person may see and do | "A person" below | |
| **A computer, a telephone, a tablet** | what was signed in or stored on it | "A lost device" below | |
| **A backup** | everything that was in it on that day, and it cannot be taken back | the keys of the payment providers, as above | everybody sets a new password. Go to step 4 at once |

The secrets of the functions stand in the dashboard under **Edge Functions**, **Secrets**. A new value counts at once.

### The service key

- **A key that begins with `sb_secret_`** can be renewed alone: make a new one, enter it where the old one stood, delete the old
  one.
- **A key that begins with `eyJ`** is of the old kind. Supabase does not renew it any more. It can only be switched off, together
  with the public key `SUPABASE_ANON_KEY`. The server functions of this version work with this pair. Without it payments, e-mails,
  notifications and the jobs that call a function stand still, and an app that was set up with the old public key does not reach the
  server.

  The way out is a new project, which has keys of its own: [Restore](OPERATIONS.md#restore).
  - **Somebody is using the key now**: switch the pair off at once, whatever stands still. Then change the signing key under
    **Project Settings**, **JWT Keys**, and revoke the old one there: everybody signs in again. Then make the new project.
  - **Nobody is using it, as far as you can see**: make the new project first, on the same day. When it works, switch the pair off
    in the old one.

### A secret with two places

One long random value stands in the secrets of the functions and in the Vault, equal in both. Make a new one with
`openssl rand -hex 32`. Put it into the Vault in the **SQL Editor**, then under the name of the secret into the functions. Between
the two the calls are refused; what waits goes out afterwards.

```sql
select vault.update_secret((select id from vault.secrets where name = 'NAME IN THE VAULT'), 'THE NEW VALUE');
```

### A person

1. **The person sets a new password**: **Forgot password?** on the sign-in page. **This ends every other session of the account.** A
   page that is open somewhere else can still show data for up to an hour. If the mailbox is in strange hands too, the person gets
   it back first.
2. **You do not reach the person**: dashboard, **Authentication**, **Users**, the person, **Ban user**. Nobody signs in with the
   account until you lift it.
3. The person looks at what else leads to the account and ends what is not theirs: their badge, the address of their calendar, the
   assistants they connected.
4. An owner or an administrator of a business: look in **Events** at which rights, members, bank details and keys were changed
   lately.
5. Somebody who answers for the installation. There are two lists, so look at both:
   - **The owner and the delegates** stand in the app under **Settings**, **Instance owner**. The owner ends a delegate there:
     **Withdraw the delegation**. If the owner has to go, these lines in the **SQL Editor** end the role and name the next one, who
     then signs in and presses **Take ownership** in the same place. Note the day and the reason beside the traces.

     ```sql
     delete from public.platform_admins where user_id = (select id from auth.users where email = 'OLD ADDRESS');
     select public.operator_record_instance_owner_claim('NEW ADDRESS');
     ```

   - **The database administrators**: `dart run tool/instance.dart db-admins --ref PROJECT-REF list` shows them, and
     `dart run tool/instance.dart db-admins --ref PROJECT-REF revoke --email ADDRESS --apply` ends the right of one. It refuses for
     the last one: name another one first (`grant` instead of `revoke`), and until then ban the account as in 2.

### A lost device

- **Of a person**: the new password above. A lost badge: **Members & plans**, the person, **Badges**, **Revoke**.
- **A tablet at the door**: **Revoke** it under **Kiosk devices**, and set a new password for the account it was signed in with.
- **A till board**: **Remove** it under **Devices**. It connects again only with a new code.
- **Your own computer or telephone**: everything that was on it got out. That is your access token, the password of the database,
  the service key, every backup and the key that opens them. Go through the table from the top. Change the passwords of your
  accounts at Supabase and GitHub, and of your mailbox, and end their other sessions there.

## 3. Is data wrong or gone

1. **The money**: the statement under "A workspace's data looks wrong" in the [disaster runbook](OPERATIONS.md#disaster-runbook),
   for each business. No rows means that the books agree.
2. **The rest**: read **Events** and the list of decisions from step 1. Ask each owner to look at members, rights and bank details.
3. **Something is wrong and can be put right in the app**: the owner does it there. Do not repair it with SQL: that leaves no trace.
4. **More is wrong or gone**: [Restore](OPERATIONS.md#restore), with the last backup from before the harm began. It brings back the
   passwords and the keys of the payment providers of that day too, so do step 2 again in the new project. Keep the old project
   until the matter is closed.

## 4. Who has to be told

**The business is responsible for the data of its members. You keep them on its behalf.** So you tell the owner of each business
concerned, without delay, also when you do not know everything yet: when it happened and when you learned of it, which data and how
many people, what may follow from it, what you have done, what they should do now, and whom they can ask. Say the rest as soon as
you know it.

**The business decides whether its data protection authority is told.** Where the GDPR applies, it has 72 hours for that after it
learned of it ([article 33](https://eur-lex.europa.eu/eli/reg/2016/679/oj#art_33)); whoever is later says why. If the risk for the
people is high, they are told too (article 34). If the server holds only your own business, you are both.

**Write the decision and its reason down, also when nobody is told.** The owner does it in the app: **Members & plans**, **Personal
data and rights requests**, **Record a privacy incident**. It then stands in **Events**, and everybody who handles personal data in
this business is told. The entry is there when the feature **Export & erasure** is on. Names and data of people do not belong into
it. You keep a note of your own, with the times, beside the traces of step 1.

**When in doubt, ask a lawyer, on the same day.** This page is no legal advice.

## 5. Afterwards

- **What let it happen becomes a private advisory, never a public issue**: on GitHub, in the repository, **Security**,
  **Advisories**, **New draft security advisory**. If you may not open one, write to the owner of the repository in private. Nothing
  about it belongs in an issue, a pull request, a commit or a public chat until the repair is out and the servers have it.
- Check that the old key is refused, and not only that the new one works.
- Make a new backup. The older ones hold the old keys.
- Write down what was hard to find on this day, and mend this page.
