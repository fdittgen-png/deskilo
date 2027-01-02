<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Running a DesKilo instance: backup, restore, rollback

#1245. `RELEASING.md` covers shipping the app. This covers the thing an
operator actually loses sleep over: the workspace's data, and what to do
on the day something is wrong with it.

DesKilo runs on Supabase. That is the whole infrastructure — Postgres,
auth, storage and a handful of edge functions — so everything here is
about one project, and there is no application server to restore.

## Before anything else: `deskilo doctor`

```
dart run tool/instance.dart doctor --ref <project ref>
```

It reads the live project and exits 1 when something needs a human, so a
schedule can act on it. It writes nothing, so it is safe to run at any
time, including in the middle of an incident.

It answers, in one pass:

| | |
|---|---|
| Schema | how many migrations applied, how many tables |
| Row-level security | on for every table, or which ones it is off for |
| Closed tables | a table with no policy that still grants to `anon` |
| Definer functions | any callable without signing in |
| Storage buckets | `avatars`, `floor-plans`, `bank-statements` and `invoice-originals` present |
| Site URL | the link every confirmation mail carries |
| Redirect allow-list | every callback the app uses |
| Confirmation e-mail | whether anybody has to click anything |
| Sign-ups | created and confirmed in seven days, and who is stuck |

The first five are the questions CI asks of a database it builds itself
(#1226); an operator on their own Supabase has neither the lints nor the
pgTAP suite, so the doctor asks them of the live project instead.

## Backup

**What we aim at: at most one day of data is lost, and the server works again within one working day.** This is a target for the
shared server, not a promise to a customer. So the last backup is never older than a day. The invoices in it are accounting records
that the law wants kept (see `PRIVACY.md`): a lost month is a legal problem, not only a nuisance.

1. **The operator's console first.** It is a program of its own, beside this repository. It makes a complete and encrypted backup
   every day. Look every day whether the last one is from today or yesterday: do not wait for a message that it stopped.
2. **The script second**, below: when you have no console, when the console did not run, and before a step you do not trust.
3. **The copies of Supabase help only inside the project.** A paid plan keeps one a day for some days, the free plan keeps none.
   They are deleted together with the project, and the files are in none of them.

### By hand

`scripts/backup.py` writes the whole installation to a folder and brings such a folder into a new installation. You need a checkout
of this repository, Python 3, `psql` and the Supabase CLI. You also need `pg_dump`, not older than the database, which is Postgres
17. When yours is older or missing, the script takes the one in the database image of the Supabase CLI: then Docker has to run.

```bash
# The address of the database, in the environment only: dashboard, Connect, "Session pooler", with the password of the database in it.
read -rs BACKUP_DATABASE_URL && export BACKUP_DATABASE_URL
mkdir -p ~/backups
python3 -B scripts/backup.py out ~/backups/2026-12-31
# The files, into the same folder. The token is a personal access token of your account at Supabase.
read -rs SUPABASE_ACCESS_TOKEN && export SUPABASE_ACCESS_TOKEN
mkdir ~/backups/2026-12-31/files
supabase storage cp --experimental -r --project-ref PROJECT-REF ss:///avatars ~/backups/2026-12-31/files
supabase storage cp --experimental -r --project-ref PROJECT-REF ss:///floor-plans ~/backups/2026-12-31/files
supabase storage cp --experimental -r --project-ref PROJECT-REF ss:///bank-statements ~/backups/2026-12-31/files
supabase storage cp --experimental -r --project-ref PROJECT-REF ss:///invoice-originals ~/backups/2026-12-31/files
find ~/backups/2026-12-31/files -type f | wc -l
```

Then pack it, for a key of your own. The second line lists what is in the archive. Only when it lists `rows.sql`, `manifest.json` and
the files, delete the folder with the third.

```bash
tar -c -C ~/backups 2026-12-31 | age -r YOUR-PUBLIC-KEY > ~/backups/2026-12-31.tar.age
age -d -i KEY-FILE ~/backups/2026-12-31.tar.age | tar -t
rm -r ~/backups/2026-12-31
```

- **The address**: the "Session pooler" ends in port 5432 and works from everywhere. The direct connection often needs IPv6. The
  "Transaction pooler", port 6543, does not work here. A sign such as `@`, `/` or `#` in the password is written as `%40`, `%2F` or
  `%23`. Put `?sslmode=require` at the end.
- **Exit 0: the backup is whole.** The script counts every table that is in a backup, in the database and again in the file. 1: a table differs or
  something does not fit, and the lines say what. 2: it could not do it. After 1 and 2 there is no folder, because half a backup is
  none.
- It changes nothing in the database, and people work on meanwhile. What they save after its first second is in the next backup.
- **The files**: `out` says how many files each bucket holds. The last command counts what arrived: the same number, or a few more
  when somebody added one meanwhile. Write the three slashes after `ss:`. With two, the name of the bucket counts for nothing.
- `manifest.json` says when the backup was made, of which version, and how many rows each table has. Note the release of your server
  beside it: the way back needs a checkout of that version.
- **The folder holds personal data in plain text**: names, addresses, bookings, invoices, bank statements, the scrambled passwords
  of the accounts, and the keys with which the businesses reach their payment providers. Only your user can read it, and only the
  person who runs the server may. Never put it into a mail, a chat, a repository or a shared drive.
- **Pack it at once.** The program is [age](https://age-encryption.org); you install it yourself. `age-keygen -o KEY-FILE` makes your
  key, once, and prints the public key. Keep a second copy of `KEY-FILE`, and keep it somewhere else than the backups. Without it
  nobody opens them, you neither.
- **Keep it where the server cannot take it along**: not in the account at Supabase, and not only on the computer you work with.
- Delete backups you no longer need. A person whose data was erased is still in an old one.

**If you made backups by an older text of this page, look into the file now.** Its first command wrote the tables without a single
row. This line counts the places where rows begin: `grep -cE '^(COPY|INSERT INTO) ' FILE`. **0 means: the file holds no data and is
no backup.** Make a new one today. The script refuses such a file and says so.

### What is in it, and what is not

| | In the backup | On the way back |
|---|---|---|
| Rows of every business: members, bookings, invoices, the ledger, stock, settings, Events, keys of the payment providers | yes, `out` | brought back by `in` |
| Accounts: the e-mail address, the password (scrambled), the profile | yes, `out` | brought back by `in`: people sign in with the password they have |
| Files of the four buckets `avatars`, `floor-plans`, `bank-statements`, `invoice-originals` | yes, the four copy commands | brought back by the four copy commands |
| Tables, functions of the database, rights, triggers on the accounts and rules on the files | no | made again by the migrations: `create` runs them |
| Server functions (Edge Functions) and their address (`push_config`) | no | made again: `create` delivers them from the checkout |
| Jobs | no | made again by the migrations ([The jobs of the installation](#the-jobs-of-the-installation)) |
| The address of the server, where it stands elsewhere: the apps, tablets and till boards, the notices of Stripe and PayPal, calendars people subscribed to | no | a person sets the new address, or pairs the device again |
| Secrets of the server functions, and their second place in the Vault | no | set anew by the person who runs the server |
| Secrets of the businesses in the Vault: accounting system, e-invoicing, e-mail sending, TSE, businesses on other servers | no | set anew by the owner of the business. The app may still show them as set |
| The key that signs the journal of the tills | no | made anew after the line under "Restore". The signatures it gave stay valid |
| Sign-in settings: addresses, e-mail server, texts of the e-mails | no | the addresses by `auth`, the rest by a person in the dashboard |
| Sessions and second factors | no, on purpose | everybody signs in again, and sets the second factor up again |
| Who answers for the installation: its owner and the delegates (`platform_admins`, `instance_owner_claims`, `instance_delegates`), the database administrators (`database_administrators`) | no, on purpose | the person who runs the server names them again: 10 under "Restore" |
| The list of the decisions about the installation (`database_authority_audit`), and the record of who looked up the owners of a business for the platform (`platform_access_log`), which those owners can read | no, on purpose | both stay in the old project. Export them there in the SQL Editor before you delete it |
| The identity of the installation (`installation_identity`), and what confirms the identity of people in it (`identity_authority`, `identity_bindings`, `identity_federation_clients`) | no, on purpose | the new installation has its own. The person who runs the server sets the rest up again, and each person confirms their identity again |
| Assistants: their settings and connections (`mcp_*`), and what each business lets them do (`workspace_mcp_*`) | no, on purpose | they are off. After the person who runs the server has set them up, the owner of each business decides anew under **Assistant access**, and each person connects their assistant again |

## Restore

Into a **new** project, always. Restoring over a live one turns a recoverable problem into two. Work in a checkout of **the version
of the backup**: `manifest.json` names it under `schema`, and it is the number of the last file in `supabase/migrations`. The script
refuses every other version. Update the server afterwards, when everything works.

```bash
# Unpack the backup, on a computer that only you use.
age -d -i KEY-FILE ~/backups/2026-12-31.tar.age | tar -x -C ~/backups
read -rs SUPABASE_ACCESS_TOKEN && export SUPABASE_ACCESS_TOKEN
# Prints the password of the new database: keep it. The last lines name the new project.
dart run tool/instance.dart create --org ORG-ID --name deskilo-restore
# Stop its jobs now: 1 below. Then the address of the NEW database.
read -rs BACKUP_DATABASE_URL && export BACKUP_DATABASE_URL
python3 -B scripts/backup.py in ~/backups/2026-12-31
supabase storage cp --experimental -r --project-ref NEW-REF ~/backups/2026-12-31/files/avatars ss:///
supabase storage cp --experimental -r --project-ref NEW-REF ~/backups/2026-12-31/files/floor-plans ss:///
supabase storage cp --experimental -r --content-type application/octet-stream --project-ref NEW-REF ~/backups/2026-12-31/files/bank-statements ss:///
supabase storage cp --experimental -r --content-type application/pdf --project-ref NEW-REF ~/backups/2026-12-31/files/invoice-originals ss:///
dart run tool/instance.dart auth --ref NEW-REF
dart run tool/instance.dart doctor --ref NEW-REF
```

1. **Before `in`, stop the jobs** with this line in the **SQL Editor** of the new project. With the rows they would begin to work at
   once, and send and invoice what the old server has done already:

   ```sql
   select cron.alter_job(jobid, active := false) from cron.job where jobname like 'deskilo-%';
   ```

2. **Nobody signs up before `in`.** The script writes only into an installation without a business and without an account. It writes
   everything in one go or nothing, and keeps it only when every table has the rows of the backup. Exit 0: it is in. 1: no, and the
   lines say why. 2: it could not do it. After 1 and 2 nothing was written, and you can call it again. If the connection breaks at
   the very end, the script cannot know: then it asks you to call it again, and that call says whether the businesses are there.
3. **The files**: their folders keep their names, so the three slashes at the end stay without the name of a bucket. The bank
   statements and the invoices need the `--content-type` as it stands there. Without it the bucket refuses the first statement, and
   the command stops. If a command stopped, call it again: it writes the same files once more. **Then compare the numbers** with
   those `in` said, with this line in the SQL Editor. A bucket without a file has no line.

   ```sql
   select bucket_id, count(*) from storage.objects group by bucket_id;
   ```

4. **`auth` is not optional**, and it is the step people forget. A project carries Supabase's own Site URL, `http://localhost:3000`,
   until somebody sets it, and every confirmation e-mail then points at a server nobody runs. If your app has an address of its own,
   add `--site-url https://...`.
5. **Set the secrets anew**: those of the functions and the Vault ("The jobs of the installation" has the list), and the server for
   the e-mails.
6. **The key of the till journal** is made anew by its job after this line in the SQL Editor:

   ```sql
   update public.counter_journal_keys set retired_at = now() where retired_at is null;
   ```

7. Compare the money: "A workspace's data looks wrong" in the disaster runbook has the statement. No rows means that the books
   agree.
8. Do again what was ended after the backup, as the next section says. Then start the jobs again; the line stands under [The jobs of
   the installation](#the-jobs-of-the-installation).
9. Point the app at the new project, and check that somebody can sign in before you tell anybody that it works. Then delete the
   unpacked folder: `rm -r ~/backups/2026-12-31`.
10. **Name the people who answer for the installation.** None of them came along, and they have to be able to sign in first.
    - **The owner of the installation.** Say in the SQL Editor who it is, with the address that person signs in with:

      ```sql
      select public.operator_record_instance_owner_claim('ADDRESS');
      ```

      The person signs in, opens **Instance owner** under **Settings** and presses **Take ownership**. In the same place they name
      their delegates again.
    - **The database administrators**, only when people here use assistants. First set the assistants up
      ([MCP](#mcp-controlled-activation-rollback-and-recovery-1633)). Then each administrator signs in and confirms their identity
      for assistants in the app. Only then this works; before, the command refuses:
      `dart run tool/instance.dart db-admins --ref NEW-REF grant --email ADDRESS --apply`

**Try it before you need it**: once a year, and after every change of how you make backups. Bring your own last backup into a new
project, note how long it took, and delete the project and the folder afterwards. Leave the jobs stopped and enter no secret there,
so that nobody gets an e-mail from it.

**A test does the same with the same script.** The `quality · database` job runs `scripts/restore_check.sh` whenever a change
touches the database; a change that does not touch it stands that job down, and the drill with it. The drill seeds
`supabase/restore/seed.sql`: two workspaces, a floor plan in each, bookings across two months, an invoice with the ledger row and
the match that settle it, an item with its movements, a purchase order with its receipt and bill, a delivery and a closed till day.
It calls `out`, then `in` with a new installation made by the migrations, and the copy has to prove itself: a backup of the copy is
the backup it came from, line for line, `reconcile_workspace()` says the same before and after, every stock balance is the sum of
its movements, no record belongs to a record of the other workspace (`scripts/links_of_a_business.py`), a new account gets its
profile, a stranger gets no file, and the owner named in the new installation before the rows came can take its ownership. A file
without rows, a backup of another version and an installation that is not whole have to be refused. Then the drill damages the copy
on purpose: it deletes a row, breaks a match, changes a movement and gives a reservation a seat of the other workspace. All four
have to be caught, because a drill that has only ever passed cannot be told apart from one that does not look. Its last line states
the seconds and bytes: they are those of the small seed on a CI machine, not of your database. What CI cannot rehearse is what
touches a real project: the files and the `auth` step. Read those twice on the day.

### What a restore does not undo

The copy is the business as it was at the moment of the backup. **What came after it is missing**: bookings, payments, invoices. The
copy would give the number of an invoice that was sent after the backup a second time. So before anybody invoices, the owner
compares the last invoice they sent with **Next number** under **Number sequences**. When that number is used already, they choose
another prefix or suffix there and ask their tax adviser what else has to be done.

Whatever was **ended** after that moment is alive again in it:

- a right or a role taken back, a member who left, an administrator removed;
- a record disposed of or anonymised;
- a connection to another business that was ended, a key of a payment provider that was replaced;
- a password that somebody changed: the older one is good again;
- **a business that left this server**: the copy has it as it was before, awake, while it works on its new server. Run
  `python3 -B scripts/business_move.py left` against the copy before anybody signs in. It compares the copy with your own file
  `~/.deskilo/businesses-that-left.json` and names each business you have to put to rest at once.

Two lists say what that was. `database_authority_audit` holds the decisions about the installation: its administrators, its keys, its
connections. It belongs to the installation and is in no backup. The activity log of each workspace (the **Events** tab, table
`events`) holds what was decided inside the business; in the copy it stops at the backup, like everything else in it. So read both in
the **old** project, from the time of the backup on. If it cannot be read any more, ask the owner of each business what was ended since
then.

The person who runs the installation makes the list; the owner of each business confirms the part that concerns their
business. **Access opens only after every line has been done again** — right taken back, record disposed of, connection
ended. Until then the app keeps pointing at the old address and nobody signs in to the copy except the person working on
it. Keep the list with the date of the restore.

**Local application rehearsal (#1974).** `scripts/restore_check.sh --application` also exercises native Auth and private
Storage, with the same `out` and `in` between two fresh disposable local Supabase stacks. Supply distinct, nonexistent absolute directories with
`--source` and `--target`, acknowledge `--disposable`, and use `--apply` to execute (otherwise it only validates the
plan). `--report` names a new file for the nonsecret result. Existing projects are refused; cleanup removes only the
stacks created by this run.

The target retains its installation identity and its own MCP settings. Source grants, identity bindings, federation
clients, sessions and MCP configuration never travel with the business data. Seeded singleton settings are
configuration, not account authority: they survive restoration unchanged, while MCP stays disabled. The rehearsal
deliberately gives the source a different endpoint and compares the target settings before and after restoration. This
local proof does not claim hosted recovery or email delivery.

## A copy of one business

`scripts/business_move.py` copies one business to a folder, says whether that copy fits on another server, and writes it into
that server, with its files: plans, pictures, bank statements, invoices as they were issued. **Use it to rehearse a move, not to
make one yet**: the business arrives at rest and nobody can start it there. The old server is never changed. And it is **no
backup**: keys, codes, devices and sign-ins are not in it.

```bash
# The address of the database stands in the environment only: the old server first, the new one for look.
read -rs BUSINESS_MOVE_DATABASE_URL && export BUSINESS_MOVE_DATABASE_URL
# For the files: the address of the same server, https://..., and its service key (Project Settings, API keys).
read -r BUSINESS_MOVE_STORAGE_URL && export BUSINESS_MOVE_STORAGE_URL
read -rs BUSINESS_MOVE_SERVICE_KEY && export BUSINESS_MOVE_SERVICE_KEY
python3 -B scripts/business_move.py out <business id> ~/moves/house     # a new folder, outside any git working tree
python3 -B scripts/business_move.py look ~/moves/house --owner <user id of the owner on the new server>
python3 -B scripts/business_move.py in ~/moves/house --owner <the same user id>    # writes, all or nothing
python3 -B scripts/business_move.py clear <number of the move> --folder ~/moves/house    # takes the rehearsal away again
python3 -B scripts/business_move.py clear-files ~/moves/house                       # only after an in that never ended
```

- `out` changes nothing. A business that belongs to an organisation, or that has something open with another one on the same
  server, is refused, with the reason (see "Before the rest: what is open with a neighbour"). A text that holds a stored key is named, and no copy is made.
- **The files need all three values of one server**: change all three when you go from the old server to the new one. The script
  stops when the storage and the database are not the same server. Without the address and the key `out` copies the rows only and
  says that the files are missing, and `in` says it again. A picture that a group has stays with the person who put it there.
- **The last copy of a business at rest**: make it more than two hours after the rest began, because an upload that was allowed before may
  still end in that time. `out` says when it is too early, and names how many files came after the rest began.
- **Room on the disk**: `out` adds up the files first and stops when less than 500 MB would stay free beside them.
- **In the folder**: `manifest.json` says what is in it, with a check sum for everything; `tables` holds the rows; `files` holds the
  files, under numbers; `files_missing.txt` is there when a row names a file the old server does not have, and lists which.
- `look` changes nothing either. It lists what is missing: the same version, room, the owner's sign-in, ids and names that
  are taken. Exit 0: it fits. 1: it does not. 2: it could not look, or the copy was altered, which proves nothing.
- `in` asks the questions of `look` again and writes the whole business in one transaction, or nothing. Before it keeps
  anything it reads every row back, compares it with the copy, looks where each key leads and lets the server judge the signed
  invoices again. The other businesses work on; at the very end whoever saves something waits a moment. It prints the number
  of the move: note it. Call it again whenever you do not know how a run ended: it finds the business, compares it, and
  writes nothing.
- **The files go in first, the rows last.** Each file is read back and compared; one that is there with other content stops the run and
  is not written over. If the run breaks off, call `in` again: it goes on with the files that are missing. If you give up instead,
  `clear-files` takes away what it had brought, as long as no business owns those files.
- **Try this first on an empty hosted project**, before you promise anybody a date: `in` with a business made up for it, then
  `clear`. `in` switches the triggers off for its own transaction (`session_replication_role`), and a host may keep that
  from you. Then it says so and nothing is written; there is no other way around it.
- What is different there: the business **is at rest** and stands under Diagnostics, Businesses, At rest. Only the owner you
  named has a sign-in; everybody else is in it with name and address and without one. What belongs to a person alone, such
  as favourites, waits for them. Links to other businesses and to accounting programs have to be made again, and a code to
  join that is taken there is a new one.
- **A business made up as an example**, to be looked at only: its invented members can have their sign-in from the start. Write a file with
  one line for each of them, the old user id, a space and the new one, and give it to `look` and `in` with `--example-people FILE`. Every
  account named, the owner's too, has to end in `.invalid`, `.test` or `.example`, which no mail can reach, and the copy must be one
  without a place, so it can never start. Nobody can say this for the members of a real business: they confirm with their own codes.
- A copy that names an account of the new server other than the owner's is refused, so a business cannot come back for now to a
  server where its people still have their accounts.
- `clear` takes away a business that came in and never started, and no other. It asks you to type the name, and keeps
  nothing unless every other row of the server is still there. With `--folder` it then takes away the files of that copy, and no
  other; if that breaks off, call it again. If the folder is gone, `--leave-files` takes away the rows only: remove the files by
  hand in the dashboard. Then `in` can be tried again.
- **The folder holds personal data in plain text** and is readable by your user only. To hand it to the operator of the
  other server, pack it with [age](https://age-encryption.org) for their public key (you install it yourself):
  `tar -c -C ~/moves house | age -r <their public key> > house.tar.age`.
- **Delete it** (`rm -r ~/moves/house`, and the packed file) as soon as you have looked or rehearsed, and tell the other operator to do the
  same. A run that is stopped removes its folder; after a crash of the machine a folder without `manifest.json` may be left.

## A business at rest

You can put one business to rest: everything in it can be read, and nothing can be changed until you wake it. Before a move that
is what makes the last copy complete. Its test room rests with it; the other businesses on the server work on.

**Update the server before you put a business to rest**, and for a move the other server too: both need the same version.
A server that a business leaves must stand at the newest version before step 6 of the move, so update it before step 3: a business that
has left rests there for good, and no later update can wake it.
See "An update stops with DKR24" below.

Only the operator can do it, with the second factor, in the app: **Diagnostics, Businesses, At rest**.

1. Ask the owner for the number of the business. It stands in the app under Workspace, Business, with a button that copies it.
2. Press "Put to rest", paste the number and press "Show business". Check the name.
3. Choose why it rests: it moves to another server, or another reason. The note is for you; nobody in the business reads it.
4. Press "Put to rest". To let the business go on, press "Wake" at its entry in the list.

- **Something is half done**: the form lists it, for example a payment at the till, an e-invoice or an e-mail being sent, or a
  message to another server. Wait until it has ended, then show the business again.
- **The server is busy**: somebody was writing for more than two seconds. Nothing was changed; try again in a moment. A backup
  that is running makes the server answer this until it has ended.
- **It arrived from another server**: such a copy has no "Wake". It starts when its move is finished. The load of the copy writes
  this reason; you cannot choose it.

**What people see.** Reading, searching, printing and exporting work as before. Whoever changes something reads that the business
is at rest, that nothing is lost and that you can be asked. The activity log says when it was put to rest and when it went on.
A person can still leave the business and have their data erased: that right does not wait, and the server counts it without a name.
Deleting the sign-in of such a person in the Supabase dashboard does not work while a business they belong to, or belonged to,
is at rest: the server refuses it and nothing is deleted. Do it after waking. What the person does in the app, leaving and having
their data erased, works all the time.
Who read or exported personal data is recorded at rest too. **What is recorded after the last copy stays on the old server.**

**Files** rest as well: nobody can add, replace or remove a plan, a picture, a bank statement or an invoice. Whoever tries to remove one
may read no reason: the file simply stays. An address for an upload that was made just before the rest works for up to two hours.

**What arrives meanwhile.**

- Payments: the provider is told to try again (Stripe and PayPal do so for about three days, Mollie for about a day). After waking,
  the reconciliation asks the provider for every payment that is still open, so a payment is booked, once, however long the rest
  was. A refund or a chargeback is not asked for again: after a rest of more than a day compare them with the provider.
- Orders and answers from businesses on other servers wait there and arrive after waking.
- E-invoices from suppliers stay with the e-invoicing service and are fetched after waking.
- Jobs pass the business by. After waking, recurring invoices and entries are made up for each month or date they were due, once; a reminder goes out for
  the step that is due then, not for every day that was missed.
- A device that worked offline: sales of the till and check-ins to a session wait on the device and are sent after waking. A
  check-in that arrives after its attendance was closed becomes a late check-in, which somebody confirms.

## Examples for visitors

You can let everybody look around in made-up businesses on your server: no account, every page, and nothing can be changed. A visitor
sees a business through the eyes of its owner or of one of its members. Nothing is shown until you show it, business by business.

In the app, with the second factor: **Diagnostics, Businesses, Examples for visitors**.

1. **Make the businesses** as test businesses, with invented people. Every e-mail address in them, those of the sign-ins included, has to
   end in `.example`, `.test`, `.invalid` or `.localhost`, or in `example.com`, `example.net` or `example.org`.
2. **Write the file of the scenario** and load it with "Load a scenario". Loading a file with the same `key` again replaces the first one.
3. **Put each business to rest** under "At rest", with "Another reason". A copy that came in with
   `scripts/business_move.py` rests already and is offered as it is. Take it away from the visitors before `clear`.
4. **Show it** with "Show to visitors" under "Could be shown". It is offered once a scenario names it.

### The file of a scenario

A scenario holds the businesses together that visitors see as one group. [island-harbour.scenario.json](../examples/island-harbour.scenario.json)
is a whole one, with invented names. Nothing in it is tied to one country or one number of businesses. The file only describes: it makes no
business and changes none.

| Line | What it holds |
|---|---|
| `format`, `version` | Always `"deskilo.scenario"` and `1` |
| `key` | A short name for the address: small letters, digits and hyphens, 2 to 40 |
| `country`, `currency` | Two and three letters, as the businesses have them: `"DK"`, `"DKK"` |
| `language` | The language of the data itself, two letters |
| `time_zone` | As in `"Europe/Copenhagen"` |
| `first_day`, `last_day` | The days the scenario runs through, as `"2027-03-01"` |
| `name`, `about` | The words by language. English has to be there; German, French, Spanish and Italian may be |
| `businesses` | 1 to 200, each with its `name`, exactly as the business has it, and its `about` |

The whole file stays under 200,000 characters, and each text under 600.

### Why a business is refused or stays closed

- **An address may belong to a real person**: the message names the tables and how many entries. Wake the business,
  change these addresses, put it to rest and show it again.
- **It has to rest first**, **it is no test business**, **the scenario does not name it**: the message says which.
- **It is connected with a business on another server**: such a business cannot be shown, because its records name somebody who is not
  asked.
- **It has no active owner with an account**, or its owner or the member runs this server: let an invented person own it.
- **Still closed**: it is shown, but it deals with a business that is not, and a bill would name that one. Show it too; both open then.

### While visitors are there

- "Take away" closes a business at once, for those inside too. It stays at rest. Waking it does the same.
- While it is shown, the invitation code of the business is one that opens nothing. Afterwards it gets a new one.
- Files, live messages and server functions stay shut for visitors.
- `instance.look_visits_per_day` at 0 lets nobody in and leaves everything else as it is. `instance.look_visits_per_visitor`,
  `instance.look_visit_minutes` and `instance.look_calls_at_once` keep visitors from being felt by the other businesses.
- The list "Visitors" counts visitors and visits by day. No address is kept.
- Whoever is signed in to your server finds the same examples in Me, below "My places". Such a visit counts like any other.
- `database_authority_audit` holds who loaded a scenario, and who showed or took away which business.

## Moving a business to another server

> **Do not move a business with members yet.** The servers know the codes with which the people confirm who they are, but the pages on
> which a member reads the code and enters it are not in the app. They come with the next version. Until then this section says how the
> switch works; rehearse with `out` and `in` as above, without a place.

At any moment at most one of the two servers can change the business. The old server lets go in one step that cannot be undone there,
and only that step shows the **release**, the code with which the new server starts. Whoever holds the password of a database can
write past every rule: the steps protect against mistakes, breaks and repeats, not against that.

Every step of the tool asks for a **pass**. Take it on the server you are working on, in the app: **Diagnostics, Businesses, At rest,
"Pass for the command line"**, with your second factor. It works for 15 minutes, and the audit names you for what is done with it.

| | Who, where | What to do | Who can write |
|---|---|---|---|
| 1 | Operator, new server | `business_move.py place <business id> --name "<name of this server>" --country DE --key <publishable key>` prints one line. Give it to the owner | the old server |
| 2 | Owner, old server | Reads name, address and country, and agrees with the second factor | the old server |
| 3 | Operator, old server | Puts the business to rest with the reason "it moves to another server" | nobody |
| 4 | Operator, old server, more than two hours later | `business_move.py out <business id> <folder> --last <place>` makes the last copy, with the files, and the first sheet for the owner. Every older copy is worthless from then on | nobody |
| 5 | Operator, new server | `business_move.py in <folder> --owner <user id>` prints the receipt and writes the second sheet for the owner | nobody |
| | Owner | **Reads both sheets, side by side, and says yes.** Without that yes nobody gives the release | nobody |
| | Operator, new server | **Make a backup of the new server now.** If it is lost after step 6, only this backup brings the business back | nobody |
| 6 | Operator, old server | `business_move.py release '<receipt>'` lets the business go, for good, and shows the release | nobody |
| 7 | Operator, new server | `business_move.py start <place>` asks for the release. The business works, and its jobs go on from the last day they did | the new server |

**Before the rest: what is open with a neighbour.** Run `out` once without `--last` before step 3: while the business rests, nobody can
finish anything. With another business of the same server, four things stop the copy. Each is one line, with the numbers of the
documents of both businesses and the id of the other one:

| The line says | What the two do |
|---|---|
| an order is proposed and not answered | The one asked accepts or refuses it |
| an order is not finished | The buyer books in what came, closes the rest or cancels; the seller invoices the order, closes its rest or cancels it. Or one of them ends the link: each then goes on with its own document alone |
| goods are on their way and not booked in | The buyer books them in, or closes the rest of its order; ending the link does not settle this |
| the link with the business ... is still open | One of the two ends it, last of all, for the supplier and for the customer |

What is finished stops nothing. The business takes its own orders, invoices, goods movements and payments along, whole. What the two
shared (the link, the linked order, what was said of a delivery) stays on the old server with the one that stays, which reads it as
before. An invoice that came over the link keeps the number it has at the seller, but nothing there can be opened from the new server.

- **After step 6** each member who opens the business on the old server first reads where it is now, and gets one push that says it has
  moved, without its name; its public card, its free places and its dates in the calendar feeds are no longer shown there.
- **The sheets for the owner.** `out` writes `owner-sheet-old-server.txt` into the folder of the copy, `in` writes
  `owner-sheet-new-server.txt` beside it; each names the file at its end. They are one page each, in the language of the business:
  how many people, bookings, invoices, payments, goods, entries and files there are, the balance of the books, the value of the stock,
  the open amounts of customers and the last number of each kind of document. Each server counts for itself, and only the lines
  "Server" and "Day" may differ. When another figure differs, `in` marks the line with "!", names what the old server had, keeps
  nothing and ends with exit 1. Print both, or send them to the owner over a way you would use for a balance sheet: no name of a
  member or customer is on them, but the figures of the business are. Delete them together with the folder.
- **The answer was lost**: call the same step again. It writes nothing twice and shows the same.
- **Step 4 refuses** while the business rests for less than the setting "Minutes a business rests before its last copy" (120), while
  a message waits for a partner, which it names, or while something is half done.
- **Step 6 refuses** when something changed after the last copy began: somebody left or was erased, a record was read, a file
  changed. Hand the copy back, make a new place and go on from step 2.
- **Back, before step 6**: press "Wake" on the old server. The last copy can never start after that. Take it away on the new one
  with `hand-back`.
- **Back, after step 6 and before step 7**: `business_move.py hand-back <place> --folder <folder>` on the new server takes the copy
  away, closes the place for good and shows a code. `business_move.py wake <business id> <place>` on the old server asks for it.
- **After step 7** only a new move leads back.
- **The old server keeps its rows**, closed. Nothing deletes them yet.
- **Your own file.** Step 6 writes the business, the place and the day to `~/.deskilo/businesses-that-left.json` on your machine
  (`BUSINESS_MOVE_LEFT_FILE` names another one). Keep it apart from the database: a restored backup from before step 6 has the
  business awake, and only this file knows better. See "What a restore does not undo".

**What to tell the members after step 7.** The business now works on the new server, and everybody signs in there with a new account.
To get the own membership back, each member first signs in on the old server once more and reads the own code there; the new server asks
for it once. Nobody else can read that code, not even you in the app: never ask for it, and tell the members to give it to nobody,
because whoever shows it first gets the membership. Somebody who can no longer sign in on the old server, or whose membership is paused
there, has no code and turns to the owner.

The new server refuses a code that was used already and says on which day, a code of an older last copy, and after ten wrong codes in an
hour every further one for the rest of that hour. A code stays good when the business moves on to a third server before its member came.
The owner should invite nobody to a membership whose member still has a code: as soon as an account takes a membership another way, by an
invitation for example, the code for it ends for good, on every later server too.

## Rollback

**The schema does not roll back, and that is deliberate.** There are no
`down` migrations. A migration that turned out wrong is corrected by a
NEW migration, for the same reason an issued invoice is voided rather
than edited: the state a system passed through is part of its history.

So a rollback is one of three things, in order of preference:

1. **A forward fix.** Write the migration that puts it right, harness it
   against a rolled-back transaction on the dev project first
   (`deskilo-supabase-migration`), apply, verify live.
2. **Point-in-time recovery**, if the plan has it and the damage is
   recent and data-shaped rather than schema-shaped.
3. **Restore into a new project** as above, and repoint the app. Anything
   written since the backup is gone; know how much that is before you
   start.

**The app rolls back independently of the schema.** Every release is a
tag, and the store keeps previous builds. Because migrations only ever
add, an older binary against a newer schema usually works — it simply
does not know about the new columns. The reverse is not true: a newer
binary expects its migrations to be applied, which is exactly what the
doctor's "Schema is behind" alarm is for.

## Version compatibility

The decision record is [ADR 0053](../decisions/0053-compatibility-of-app-installation-and-features.md): three numbers, what a person sees per installation, the rules of change. The table below is what is supported today. The app carries its compatibility number (#3726); an installation states its floor with `deskilo_app_floor()` (migration 0900; default none, so every installation answers "no floor" until a later, separate migration raises it). The guide section is "When an installation requires a newer app" (`user.advanced.app-floor`).

| | |
|---|---|
| App ← schema | an older app on a newer schema: **supported**, it ignores what it does not know |
| App → schema | a newer app on an older schema: **not supported** — run `instance.dart install` |
| Version | `select public.deskilo_schema_version();` — the number of the last migration applied, written by the migration itself (#1312). Readable without signing in. Row counts in `supabase_migrations` are not a version: hosted projects record timestamps there |
| Bundle | Each build of the app makes it from `supabase/` and ends with an error when the newest migration is not the one the app asks for; the app refuses a bundle of another version |
| App floor | `select public.deskilo_app_floor();` — the oldest app compatibility number the installation accepts; null means every app. An app below it shows one screen (what happened, how to update on this platform, the Server screen, sign out); an app at or above it notices nothing. A floor that could not be read never blocks, and a refusal once read is kept while the installation cannot be asked. **Raise it only in its own migration**, after apps that read it have been available for the support window, never in the file that first needs it. Testers on the reference installation are blocked the moment it is applied. It is a courtesy for apps that know it: an old contract is ended by the server function that stops answering, not by the floor |
| Release gate | before any upload the release train reads the installation the track ships to (`contracts/release/installations.json`) with `tool/release_gate.dart`: ready (schema at least what the candidate needs, floor at or below its compatibility number) publishes; behind names the missing migrations and stops; not verified (timeout, refusal, a body that is not a number) stops too. It reads two public functions as anon and changes nothing |
| Support window | the platform setting `apps.support_window_days` (default in the settings registry, edited under Profiles → Platform settings): how long an older app stays accepted after a newer one is available on the slowest channel. Order: widen the server (migrations, then functions), make the app available, wait the window, then raise the floor in its own migration. Undo a raise by lowering the floor in a new migration |
| Postgres | the hosted projects run 17.x; `supabase/config.toml` pins the local stack to the same major so CI tests what production runs |

## What a migration will do to your instance

Every migration from 0226 on carries, on its second line, one of three
tags (#1312):

| tag | means |
|---|---|
| `-- risk: additive` | adds tables, columns, functions or policies; nothing existing changes shape |
| `-- risk: transforming` | rewrites existing rows or function bodies; the data survives, its meaning may move |
| `-- risk: destructive` | drops or deletes something; the file names the backup to take first |

Before upgrading a customer instance, read the tags of the migrations it is
missing — `grep -h '^-- risk:' supabase/migrations/0NNN_*.sql` over the
range after its `deskilo_schema_version()`. A `destructive` one means a
backup as described above, taken and verified, before anything runs. The
forward-fix rule still holds; the tag only tells you which upgrades need a
backup you have actually restored once.

A migration that stops with `deadlock detected` (SQLSTATE 40P01) met another
process of the database, each waiting for a table the other one held. It runs as
one transaction, so it has changed nothing: start the same migration again, then
go on with the next. If it stops the same way again, look for the other process
in the database log, where the lines after the error name both.

### An update stops, or the server is lost in the middle of one

Each migration is applied as a whole or not at all, also when the connection breaks. So a stopped update leaves a working server at the
version before the migration that stopped: `select public.deskilo_schema_version();` says which. People can go on working with it.

1. **Look at the error first.** The sections above and below have the two that are known. Change nothing by hand.
2. **Go on.** `dart run tool/instance.dart install --ref PROJECT-REF` starts with the migration that stopped and runs only what is missing.
   Nothing is lost. If the same one stops again, leave the server at its version and report the number of the migration and the error.
3. **The server does not work, but it can still be read**: make a backup of it now, as under "By hand". It has everything up to this
   minute, and it is of the version at which the update stopped. Bring it into a new project as under "Restore". You need a checkout that
   ends at that version: when there is none, move the files with a higher number out of `supabase/migrations` before `create`, and back
   again before you update.
4. **The server is gone**: take the last backup and the checkout of its version, as under "Restore", and update the new server when it
   works. What people did after that backup is missing. Ask them for it.

**Make a backup right before each update.** Then the fourth case loses minutes and not a day.

Every night a check breaks an update in the middle and goes all three ways: [what it shows, and how long it took](../testing/BROKEN_UPGRADE.md).

### An update stops with DKR24

The migration writes to a business that is at rest, and the server refused it
as a whole: nothing of it is half done, and the migrations before it stay. The
server works on with the version it has. From 1560 on a migration writes to the
businesses at rest too, or its file says why not. For one that stops, look
under **Diagnostics, Businesses, At rest** why each business rests:

- **It moves to another server, or another reason**: press "Wake", start the same
  migration again, go on with the next ones, then put the business to rest
  again. While it is awake its people can write. A last copy made before can
  never start after that: take it away on the new server with `hand-back`, update
  that server too, and go on from step 2 of the move.
- **It arrived from another server** and has not started: it has no "Wake". Finish
  its move, or take the copy away (`hand-back`, or `clear` for a rehearsal), then
  start the migration again.
- **It has left this server**: it has no "Wake" either and rests for good. Leave
  the server at its version, change no row and no trigger by hand, and report the
  number of the migration: it needs a correction in a new version.

## MCP: controlled activation, rollback and recovery (#1633)

MCP (assistants acting for a person) ships **off**. Native sign-in and
every native workflow work the same whether it is off, pending or on; it is
switched on for exactly one installation, by the infrastructure operator,
after the target has been measured. Every command below is operator-only
(the Management API token in `SUPABASE_ACCESS_TOKEN` is the authority; no
workspace role or app administrator can run them), reads secrets from the
environment only, and writes nothing without `--apply`.

The inspection separates six areas, and only a measured pass passes — a
fact that could not be read is `UNKNOWN` and blocks like a failure:

| Area | What is measured |
|---|---|
| nativeAccess | schema version, Site URL, redirect allow-list (`deskilo://**` and the app's own path), confirmation link, recovery **code** template, OTP settings, custom SMTP — from configuration; no mail is ever sent |
| canonicalFederation | the identity authority; the Auth URL confirmed by its own discovery document (never built by appending `/auth/v1`); the canonical issuer, federation provider and upstream callback (`<Auth URL>/callback`, `--canonical-ref`); the identity hook; an asymmetric signing key; a Site URL that is the app, not Auth |
| databaseEligibility | administrators exist and each is a bound identity (counts only) |
| workspaceExposure | how many workspace policies expose operations (counted, not a gate) |
| userConsent | how many connections are active (counted, not a gate) |
| mcpRuntime | the delegated-token guard, the catalogue and routine contract of this release, classified outputs and disclosure ceiling, limits, approved clients registered in Auth, the OAuth server capability, the deployed endpoint refusing an anonymous call, `DESKILO_INSTALLATION_ID` and `DESKILO_MCP_EPOCH` matching the database (by digest), the protected-resource metadata |

The sequence. Each line is run by `test/tool/mcp_runbook_test.dart`
against a fixture in the state named after `target:`, and must exit as
stated.

```mcp
# 1. Inspect while MCP is off. Exit 0 = ready for a CONTROLLED activation:
#    nothing has run through MCP yet, so this is not a business test.
dart run tool/instance.dart mcp-inspect --ref <ref>                     # expect: exit 0 (target: off)
dart run tool/instance.dart mcp-inspect --ref <ref>                     # expect: exit 1 (target: unconfigured)
# 2. Enable exactly that installation and epoch. Dry run first; --apply
#    re-measures and the database refuses stale evidence.
dart run tool/instance.dart mcp-enable --ref <ref> --installation <installation> --epoch <epoch>          # expect: exit 0 (target: off)
dart run tool/instance.dart mcp-enable --ref <ref> --installation <installation> --epoch <epoch> --apply  # expect: exit 0 (target: off)
# 3. One read-only pilot call with the pilot user's own delegated token
#    (DESKILO_PILOT_TOKEN, from the ordinary consent flow). Any failure
#    switches MCP off again; guards, containment and the audit stay.
dart run tool/instance.dart mcp-pilot --ref <ref> --installation <installation> --workspace <workspace>   # expect: exit 0 (target: on)
dart run tool/instance.dart mcp-pilot --ref <ref> --installation <installation> --workspace <workspace>   # expect: exit 1 (target: pilot-fails)
# Rollback or incident: switch off FIRST, then roll back components.
dart run tool/instance.dart mcp-disable --ref <ref> --installation <installation> --reason rollback --apply  # expect: exit 0 (target: on)
# Restore or clone: reset authority (refused while on). The epoch moves;
# redeploy the endpoint with the new DESKILO_MCP_EPOCH; provision
# administrators again with the operator's own authority.
dart run tool/instance.dart mcp-reset --ref <ref> --installation <installation> --reason "restore drill" --apply  # expect: exit 1 (target: on)
dart run tool/instance.dart mcp-reset --ref <ref> --installation <installation> --reason "restore drill" --apply  # expect: exit 0 (target: off)
dart run tool/instance.dart db-admins --ref <ref> grant --email <address> --apply
```

**Lost the last administrator.** MCP stops by itself (0310). Recovery is
the operator's `db-admins grant … --apply` for a person who already signed
in and holds a verified identity binding — never a workspace owner, never
the first account to arrive. Then `mcp-inspect` again: a cached pass from
before is not evidence (the fingerprint moved).

**What these commands do not prove.** A local or CI run proves the
release; it says nothing about a customer's hooks, clients, audience,
mail delivery or IdP. Only `mcp-inspect` against that target does, and
only `mcp-pilot` there proves one real read-only call.

**The endpoint is stateless (#2393).** Every MCP request is one POST and
one JSON answer: no `Mcp-Session-Id`, no stream held open, no request
from the server to the client. That is why a sensitive write stops at
`requires_confirmation` and is confirmed in the DesKilo app (native
confirmation) instead of an elicitation round-trip. Arguments are checked
against the contract's schema before the database (`error.fields`); a
bearer is verified against the project's published keys before Auth is
asked; a rate limit is also an HTTP 429 with `Retry-After`. The token is
not yet bound to the resource by audience (RFC 8707): until the
authorization server emits it, the installation id and the epoch header
are the binding.

## Disaster runbook

**"A key got out", "somebody was in an account", "my computer is gone".** One page says what to do
first, in five steps: [A key got out, or somebody got in](INCIDENT.md).

**"Nobody can sign in."** Run the doctor. If it says the Site URL is
`localhost`, that is the whole answer: `instance.dart auth --ref <ref>`.
If it says accounts are stuck, they are people who tried and will not try
again unprompted — fix the cause, then tell them.

**"A workspace's data looks wrong."** Do not start by writing SQL. Run
the reconciliation first — it compares invoices, the ledger and the
payments and names what disagrees. It answers only somebody who may see the finances, so in the
**SQL Editor** ask it in the name of the owner:

```sql
with owner as materialized (
  select workspace_id, set_config('request.jwt.claims', json_build_object('sub', user_id, 'role', 'authenticated')::text, true)
  from public.members where workspace_id = '<workspace id>' and is_owner and status = 'active' limit 1)
select r.* from owner, public.reconcile_workspace(owner.workspace_id) r;
```

No rows means the money agrees with itself and the problem is elsewhere.

**"We deleted something we should not have."** The ledger and the
invoices cannot be deleted at all (0212, `invoices_no_mutation`), so the
accounting record survives most mistakes by construction. Reservations
and plan objects can go; those come back from a restore.

**"The project is gone."** Restore, above. This is the scenario your
own backup exists for, and the only one you cannot improvise.

## The recovery e-mail's language (#3812)

The recovery e-mail reads in the account's language. The server writes the
language into the account's Auth metadata (`locale`, migration 0743), and the
template `supabase/templates/auth/recovery.html` branches on it. A local stack
reads both from `supabase/config.toml`. A hosted project does not: its Auth
e-mail settings are the operator's to deploy.

1. In the project's Auth settings, open the "Reset password" template.
   Replace its body with the whole of `supabase/templates/auth/recovery.html`.
   Set its subject to `DesKilo`, the product name only: a subject cannot
   follow the account's language.
2. Check one account per language: English, French, German, Spanish and
   Italian.
   - Set the app's language in Me › Settings.
   - Sign out, and ask for a new password.
   - The e-mail reads in that language.
   - Its code sets a new password once, and is refused a second time.
3. Check an account with no language set. Its e-mail reads in English.

The language decides nothing but the words: no authorization reads it.

## Till boards: the cashier's key (#4454)

A till board sells as the cashier who authorized it. The `embedded-till`
function keeps that cashier's sign-in sealed in the database with a key of its
own. Without the key, no cashier can authorize a board: the function answers
`terminal_not_configured`. Boards still connect and wait for approval.

1. Make the key: 32 random bytes, base64.
   `openssl rand -base64 32`
2. Give it to the function, on the project the boards use:
   `supabase secrets set EMBEDDED_TILL_TOKEN_KEY=<the key>`
3. Keep it only there. It is not in the app, the setup page or an export.
   The database holds what it sealed, never the key.
4. Changing the key ends every running authorization: each cashier authorizes
   their board again. Nothing sold is lost.

A board's command reaches the till's own functions with the cashier's sign-in,
so the cashier's rights and the business's features decide, as in the app.
An authorization ends at the earlier of the cashier's own sign-in and the
business setting `counter.terminal_operator_minutes` (30 minutes by default).
Signing out ends it at the next command.

## Suppliers' e-invoices: the hourly read

A business that receives its suppliers' invoices from an e-invoicing platform
gets nothing by itself until two functions are delivered and share one secret
with the database. Everything else is set by the business on its page
**E-invoicing platform**. `PROJECT-REF` is the reference of your Supabase
project.

1. Make one long random value, and keep it out of chats and files:
   `openssl rand -hex 32`
2. Give it to the functions: Supabase dashboard, **Edge Functions**,
   **Secrets**, key `EINVOICE_RECEIVE_SECRET`.
3. Give the same value to the database, in the **SQL Editor**:
   `select vault.create_secret('THE LONG VALUE', 'deskilo_einvoice_receive_secret');`
   The two must be equal, or the function refuses the call.
4. Deliver both functions from a checkout of the repository. If it asks for a
   login first: `supabase login`.
   `supabase functions deploy receive-e-invoice --project-ref PROJECT-REF --use-api`
   `supabase functions deploy send-e-invoice --project-ref PROJECT-REF --use-api`
5. The row `push_config` must name your project's functions, as it does for
   notifications: `dart run tool/instance.dart push --ref PROJECT-REF` sets it.
6. In the app, the business switches on **E-invoice delivery to customers**
   under **Features**, connects its platform under **E-invoicing platform**,
   taps **Check the connection** and sees that **Receive suppliers’ invoices**
   is on. An hour later the line below that switch says when the platform was
   last asked.

The second way for step 4 is the workflow **Publish · Edge functions**, one run
for each function with `deploy` ticked. It needs the repository secrets
`SUPABASE_ACCESS_TOKEN` and `SUPABASE_PROJECT_REF`. Without them the run ends
green and delivers nothing: read its summary. **Deployed** means that the
function was delivered, **Not configured** that it was not.

How to see that it works: the job `deskilo-einvoice-receive` runs at 13
minutes past every hour and calls `einvoice_receive_tick()`. It answers

- `idle`: no business has receiving switched on, or none of them is ready;
- `not_configured`: the Vault secret or the address of the functions is missing;
- `posted`: the function was called. What it found stands on the page
  **E-invoicing platform** of each business.

Without `pg_cron` nothing runs by itself: call `einvoice_receive_tick()` once
an hour with the service role. To change the secret, set both places again;
between the two the hourly read is refused, and the next hour catches up.

## Accounting systems: the function that delivers to them

`accounting-connect` signs a business in to its accounting system and sends the
entries of its books there. The database updates itself, this function does
not: deliver it again after each update, from a checkout of the repository.
`PROJECT-REF` is the reference of your Supabase project; `supabase login`
comes first if it asks for one.

`supabase functions deploy accounting-connect --project-ref PROJECT-REF --use-api`

The workflow **Publish · Edge functions** is the second way, as described for
the hourly read above.

Deliver it before or after the migration that puts the till in the books: both
are safe. An older function cannot send what that migration adds, so the
database lets it leave those entries. Until the new one is delivered

- the entries of the till, and the invoices paid at the till or through a
  payment provider, wait. Nothing of them is sent;
- each of them stands under **Transfers** of the business with the state
  **Waiting for an update** and the reason;
- every other entry, a payment on the bank or a payout for example, goes out as
  before.

After that the business delivers the period again. What waited is then sent
once and in full; nobody has to clear anything.

The migration that matches the money of the till (cash brought to the bank, a
bill paid from the drawer) adds one kind of entry. The function needs no fixed
order with it here either, but deliver it again: an older one sends such an
entry to Xero on a bank account, which Xero refuses with its own words, while
the new one says what to enter by hand. The apps need more care. A version from
before that migration does not know the entry: it says so and exports nothing.
Tell the businesses to update the app on every device before they export a
period with sales at the till.

## Businesses on other servers: the messages between two servers

A business on this server can connect with a supplier or a customer whose
business lives on another DesKilo server. That needs two functions, one secret
they share with the database, and the other server named on both sides.
`PROJECT-REF` is the reference of your Supabase project.

1. Make one long random value, and keep it out of chats and files:
   `openssl rand -hex 32`
2. Give it to the functions: Supabase dashboard, **Edge Functions**,
   **Secrets**, key `BUSINESS_OUTBOX_SECRET`.
3. Give the same value to the database, in the **SQL Editor**:
   `select vault.create_secret('THE LONG VALUE', 'deskilo_business_outbox_secret');`
   The two must be equal, or the function refuses the call. The value is of this
   server alone: the operator of the other server makes their own.
4. Deliver both functions from a checkout of the repository. If it asks for a
   login first: `supabase login`.
   `supabase functions deploy business-inbox --project-ref PROJECT-REF --use-api`
   `supabase functions deploy business-outbox --project-ref PROJECT-REF --use-api`
   `business-inbox` takes what other servers send, `business-outbox` sends.
5. The row `push_config` must name your project's functions, as it does for
   notifications: `dart run tool/instance.dart push --ref PROJECT-REF` sets it.
   This server takes its own address from there:
   `https://PROJECT-REF.supabase.co`. Give that address to the operator of the
   other server, and ask for theirs.
6. In the app, open **Diagnostics**, then **Businesses**. Under **Other servers
   this server works with** choose **Add server** and enter the address of the
   other server: `https://` and its name, nothing after it. The app asks for
   your second factor. The other operator adds your address in the same way. As
   long as only one side has done it, no connection comes about.
7. A business then switches on **Orders with linked businesses** and
   **Businesses on other servers** under **Features**. What it does from there
   stands in the user guide, "Connect with a business on another server".

Purchase orders and their answers travel over the same connection and need no
further step here. Deliveries, invoices and payments do not travel yet. Keep
both servers on a version that knows these orders: a server that does not know
them refuses the message, and the buyer reads **Please check** on the order,
which is then a draft again.

The second way for step 4 is the workflow **Publish · Edge functions**, as
described for the hourly read above.

How to see that it works: the job `deskilo-business-outbox` runs every minute
and calls `business_outbox_tick()`. It answers

- `idle`: nothing is due. This is the usual answer.
- `not_configured`: a message is due, but the Vault secret or the address of the
  functions is missing;
- `posted`: the function was called. A server that gave no answer (`no_answer`)
  and a message that was not sent (`not_sent`) stand in the log of
  `business-outbox`.

The answer `idle` alone does not prove the set-up, because it comes before the
secret is looked at. The proof is a connection between two test businesses, one
on each server, that both show as **Connected**.

The list under **Diagnostics**:

- An empty list means that businesses here connect only with businesses on this
  server. The app then offers them no other server.
- A line above it says when this server does not know its own address: repeat
  step 5.
- **Remove server** ends no connection. Messages to that server wait, and what
  it sends is not taken; it keeps trying. New connections with it are refused.
  When you add the server again, what waits goes out within the hour.
  A business can still end its connection on its own side.

A message that gets no answer is sent again, first after a minute, then at
growing intervals of at most about six hours. After 14 days the business reads **A message
did not arrive**; the message is still tried. The settings `Days before a message
that does not arrive is reported` and `Days an invitation to another server stays
open` (7) change these times.

Without `pg_cron` nothing runs by itself: with the service role, call
`business_outbox_tick()` every minute and `remote_link_secrets_purge()` once a
day. The second one, the job `deskilo-remote-link-secrets`, removes the secrets
of invitations that ran out and of connections that ended a month ago. To change
the secret, set both places again; between the two the calls are refused, and
what waits goes out afterwards.

## The jobs of the installation

The database does part of the work by itself, with the scheduler `pg_cron`:
the function `public.scheduled_jobs()` lists every job of this version with
its time and its command. What each did, when it last ran and what is stuck
stands in the app under **Diagnostics**, **Jobs**, and `doctor` reports what is
wrong. The user guide says what each message means:
[The jobs of the installation](../wiki/User-Guide.md#the-jobs-of-the-installation).

The migrations schedule the jobs only where `pg_cron` is there at that moment.
Switched on later (dashboard, **Database**, **Extensions**), it knows none of
them. This line in the **SQL Editor** schedules what is missing and leaves the
others as they are:

```sql
select cron.schedule(j.job, j.schedule, j.command) from public.scheduled_jobs() j where not exists (select 1 from cron.job c where c.jobname = j.job);
```

This one switches on again what somebody paused:

```sql
select cron.alter_job(jobid, active := true) from cron.job where jobname like 'deskilo-%' and not active;
```

A job that is **not set up** calls an edge function and finds no address or no
secret. The address is the row `push_config`, which
`dart run tool/instance.dart push --ref PROJECT-REF` writes. The secret is one
long random value (`openssl rand -hex 32`) in two places, equal in both: the
dashboard under **Edge Functions**, **Secrets**, and the Vault, with
`select vault.create_secret('THE LONG VALUE', 'NAME IN THE VAULT');`

| Job | Function to deliver | Secret of the function | Name in the Vault |
|---|---|---|---|
| `deskilo-settlement-poll` | `settlement-poll` | `SETTLEMENT_POLL_SECRET` | `deskilo_settlement_poll_secret` |
| `deskilo-payment-reconcile` | `payment-reconcile` | `PAYMENT_RECONCILE_SECRET` | `deskilo_payment_reconcile_secret` |
| `deskilo-invoice-originals-sweep` | `maintenance` | `MAINTENANCE_SECRET` | `deskilo_maintenance_secret` |
| `deskilo-counter-journal-sign` | `counter-journal-sign` | `COUNTER_JOURNAL_SECRET` | `deskilo_counter_journal_secret` |
| `deskilo-einvoice-receive` | `receive-e-invoice` | `EINVOICE_RECEIVE_SECRET` | `deskilo_einvoice_receive_secret` |
| `deskilo-business-outbox` | `business-outbox` | `BUSINESS_OUTBOX_SECRET` | `deskilo_business_outbox_secret` |

`deskilo-payment-reconcile` also names the businesses whose payment messages
nobody can read. The functions `stripe-webhook`, `mollie-webhook` and
`paypal-webhook` keep one line for each business and provider while the access
is missing and answer 503, so that the provider sends the message again. The
job takes the line away at its next run once the access is whole again, be it
the business's own or the one of the installation. While the job is not set up
the line stays.

## What is deliberately not here

**No Docker Compose.** DesKilo is a Supabase application, not a
self-contained stack: `create`, `install` and `auth` are the three
commands, and they are already one each. A Compose file would have to
reimplement auth, storage and the edge runtime to be honest, and a
Compose file that only runs Postgres would suggest the rest is optional.
If self-hosting Supabase itself is wanted, that is their
`docker-compose.yml` and it is out of this repository's scope.
