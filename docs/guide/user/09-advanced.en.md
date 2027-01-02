<!-- anchor: user.advanced.overview -->
## Advanced

**Audience:** Owner · Operator

The things around the everyday work: the test side of a space and the real one, assistants, the task recorder and its guided tours, the demo, the apps on each device, and what to do when something does not work.

In this chapter:
- [A space has two sides](help:user.advanced.environments) · [Enter a side](help:user.advanced.enter-environment) · [A test space](help:user.advanced.test-space) · [Who may deploy](help:user.advanced.deploy-permissions) · [Deploy between the sides](help:user.advanced.deploy) · [Workspace status and the year archive](help:user.advanced.status-archive)
- [Your own server](help:user.advanced.own-server) · [When an installation requires a newer app](help:user.advanced.app-floor) · [Release a new version](help:user.advanced.releases)
- [Assistants](help:user.advanced.assistants) · [Connect an assistant](help:user.advanced.assistants-connect) · [Approvals](help:user.advanced.assistants-approve) · [What assistants may do](help:user.advanced.assistants-policy) · [Error reports](help:user.advanced.error-reports)
- [The task recorder](help:user.advanced.recorder) · [Record a task](help:user.advanced.recorder-record) · [Review a recording](help:user.advanced.recorder-review) · [Make a guide](help:user.advanced.guide-make) · [Follow a guide](help:user.advanced.guide-play) · [The circle menu](help:user.advanced.guide-circle) · [Edit a guide](help:user.advanced.guide-edit) · [Privacy of recordings](help:user.advanced.recorder-privacy)
- [The demo workspace](help:user.advanced.demo) · [Filming mode](help:user.advanced.filming)
- [Platforms](help:user.advanced.platforms) · [Support details](help:user.advanced.support) · [When something does not work](help:user.advanced.troubleshooting)
- [The app's words](help:user.advanced.glossary) · [Accessibility and keyboard](help:user.advanced.accessibility) · [More help](help:user.advanced.help)

<!-- anchor: user.advanced.environments -->
### A space has two sides

**Audience:** Owner

You want a place to try things out without touching the real bookings and invoices. A space can come as a pair: a test side and a real side, with the same name.

<p><img src="images/user-advanced-environments.en.jpg" width="280"></p>

**Steps**

1. When you create a space, keep **Create the test and real pair** ticked. Both sides belong to you from the first second.
2. Already have a space on its own? Open [Settings](app:/settings), go to **Governance** and tap **Create its twin**. The configuration is copied once.
3. From then on the two sides are independent. Only a deployment moves anything from one to the other.

**Good to know**

- The test side is called **Test — for trying things out**. The real side is **Real — the invoices are owed**.
- Every document printed on the test side carries a watermark, so it cannot be mistaken for a real one.
- **Create its twin** only appears when the **Environment pairs** feature is on, and only to the owner or a co-owner. Deploying between the sides belongs to the holders of the deploy permissions.
- Members, bookings, invoices and payments are never copied between the sides.

**See also:** [Enter a side](help:user.advanced.enter-environment) · [A test space](help:user.advanced.test-space)

<!-- anchor: user.advanced.enter-environment -->
### Enter the real side or the test side

**Audience:** Everyone

You want to open a space on the side you need. Your account sees both sides of a pair, each with its own button.

**Steps**

1. Open [My places](app:/me/spaces) and find the business.
2. Tap **Open** for the real side, or **Open test business** for the side to practise on.
3. Or open [Profiles](app:/profiles): the pair is one card. Tap it, then **Choose an environment** between **Test** and **Real**.

**Good to know**

- A side you may not enter is greyed out and does nothing.
- A person who is a member of the real side is always a member of the test side too.
- Bookings and invoices on the test side are for practice. **Me** marks each business that holds test data and never counts its invoices in what you owe.

**See also:** [Who may deploy](help:user.advanced.deploy-permissions)

<!-- anchor: user.advanced.test-space -->
### What a test space is for

**Audience:** Owner

You are about to change prices, rules or the plan and want to see the effect first. Do it on the test space.

**Steps**

1. Enter the test side with **Open test business**, on [My places](app:/me/spaces).
2. Configure, import a space file, invite a colleague, issue a trial invoice, move seats, print.
3. When it is right, [deploy it to the real side](help:user.advanced.deploy).

**Good to know**

- The **Workspace type** switch in [Settings](app:/settings) (under **Governance**) says which kind a space is. Only the owner and co-owners see it.
- Declaring a space real asks **Declare this workspace real?** — the banner goes away and documents lose their watermark. Invoices already issued keep the watermark they had.
- Declare it real only when the invoices leaving the space are really owed.
- **Decide as the second person (test side)**: on a test side that was never live, its owner takes the decisions that wait for a second person: a request, a supplier bill, a payment, a claim, a credit note. The page names who would decide on the live side, and the history says it was decided alone on the test side. A space that was live keeps asking its second person, also after it was switched to test.
- An invoice, a reminder or a purchase order you e-mail from the test side goes to you, never to the customer or the supplier. Its subject starts with [Test], and the page says so before you send it. A notification from the test side says at its start that it is a test.
- Under the **Workspace type** switch, the test side of a pair says what it holds. **Show invented names here** replaces the names, addresses and photos on the screen with invented ones, on this side only; nothing stored changes.
- When you invite someone, you can choose whether they also reach the real space: **Also give access to the real space**. They join the test space either way.

**See also:** [A space has two sides](help:user.advanced.environments)

<!-- anchor: user.advanced.deploy-permissions -->
### Who may deploy and enter the real side

**Audience:** Owner · Co-owner

You decide who may touch the real side. Three permissions in the role matrix control it.

**Steps**

1. Open [Roles](app:/roles).
2. Find **Enter the real workspace**, **Deploy to the test side** and **Deploy to the real side**.
3. Switch each on for the roles that need it.

**Good to know**

- Owners and co-owners hold all three. Administrators hold **Deploy to the test side** and **Enter the real workspace**. Members hold none until you give it.
- Whoever may deploy to the real side may always deploy to the test side.
- A role enters the real side only while it holds **Enter the real workspace**: an invitation or a join into the real side is refused otherwise, and the app says why.

**See also:** [The role matrix](help:user.roles.matrix) · [Deploy between the sides](help:user.advanced.deploy)

<!-- anchor: user.advanced.deploy -->
### Deploy between the two sides

**Audience:** Owner · Co-owner · Administrator

You settled the configuration on one side and want the other to have it.

**Steps**

1. Stand on the side you want to write, and open [Settings](app:/settings) → **Governance** → [Deployment](app:/deployment).
2. Tick what should travel. Entities are grouped as **Configuration**, **Master data** and **Reports**; what an entity **needs** is ticked with it.
3. Tap **Pull from Real…** (from the test side) or **Pull from Test…** (from the real side).
4. Read the preview: **What changes on the real side**, or on the test side. When both sides agree, it says **No change**.
5. Confirm. The question names the side that is written: **Deploy into this test business?** or **Deploy into this real business?**

**Good to know**

- A deployment always goes into the side you stand on. Nothing can be pushed onto the other side by mistake.
- The preview names each row that stays out, with the reason; after the deployment you read the same again.
- Every deployment lands in the **Journal**. **Roll back** on the latest one puts back what the side held before.
- Floor plans are merged: what only this side has is kept, because a seat may hold a booking. Badge tags never travel.
- Members, bookings, invoices, payments, events and credentials never travel.
- The entry only shows when the **Deployments** feature is on, the space has a twin, and you hold a deploy permission.

**See also:** [Who may deploy](help:user.advanced.deploy-permissions)

<!-- anchor: user.advanced.status-archive -->
### Workspace status and the year archive

**Audience:** Owner · Administrator · Billing administrator

You want one look at what the space invoiced and collected, and a complete file of the year for your records.

**Steps**

1. Open [Workspace status](app:/money/status). Pick the months in **From** and **To**.
2. Read **Invoiced**, **Credit notes taken off**, **Payments matched**, **Payments received**, **Expenses reimbursed**, **Expenses shared out** and **Credits granted**; **Net** sums it up. Tap the printer to **Print the status**.
3. For the yearly file, choose **Year archive (zip)** in the invoice exports.

**Good to know**

- **Invoiced** is what every other page says for these months: the credit notes are taken off already, and stand beside it.
- **Net** is neither a profit nor a bank balance. Matched and received payments overlap, so do not add them together.
- The status appears when the **Workspace status** feature is on.
- A test space produces files marked DEV: they are not the real books.

**See also:** [Workspace report](help:user.workspace.export.workspace-report)

<!-- anchor: user.advanced.own-server -->
### Run your own server

**Audience:** Operator · Owner

You want your community's data on a server you control, or you belong to an organisation that runs one.

**Steps**

1. Read how a server is set up in [How to run your own](help:user.backend.how).
2. On each device, point the app at it: [Your own server](help:user.backend.server).
3. Check [Privacy and account](app:/me/account) → **Connected servers**: it lists the servers this account uses.

**Good to know**

- The app points at one server for sign-in; **This device uses** shows which. The other servers you belong to appear under **Connected servers**.
- An invitation is only checked on its own server, so join a space while the app points at the server that issued it.
- An operator can switch assistants on for the whole installation — see [Approvals](help:user.advanced.assistants-approve).

**See also:** [Your own server](help:user.backend.server)

<!-- anchor: user.advanced.app-floor -->
### When an installation requires a newer app

**Audience:** Operator · Owner

An installation can say that only a newer app may be used with it. You want to know when that is justified and what your testers and members will see.

**Steps**

1. Raise the floor only when an old app would be wrong, not merely incomplete: a security fix, or a change in what stored data means. Missing features are not a reason.
2. Raise it in a change of its own, and only after the newer app has been available to every tester and member for the support period. Testers on the reference installation are blocked the moment the floor is raised.
3. Tell people first which app to install, and where: the store they installed from, the releases page, or reloading the web app.
4. Afterwards, open the app on an older device and check that **This app needs an update** appears.

**Good to know**

- An app below the floor sees one screen, **This app needs an update**, with how to update on its platform, **Check again**, **Server settings** and **Sign out**. Help, privacy and the demo stay open.
- The floor belongs to one installation: the same app keeps working on every other installation the person uses. When only the installation of one business refuses the app, only that business shows the screen, which then also offers **Back to Me**; your other businesses stay open.
- If the floor cannot be read, the app is not blocked. A refusal that was already read stays until a newer answer lifts it, and the app asks again when you return to it.
- The floor is a courtesy to apps that know it, not a lock: money and permission rules are decided by the server whatever the app.

**See also:** [Run your own server](help:user.advanced.own-server) · [Platforms](help:user.advanced.platforms)

<!-- anchor: user.advanced.releases -->
### Release a new version: the server first

**Audience:** Operator

You run an installation and a new version of the app is coming. The server is always updated before the app, and an older app is never shut out without warning.

**Steps**

1. Update the server first: apply its new migrations, then its functions. Nothing changes for members: an app already installed keeps working, because the server only adds.
2. Publish the app. Before any upload, the release train reads the installation it ships to and stops, naming the missing migrations, when the installation is behind, refuses the new app or cannot be read. Once the app is out, the server's version reads *Up to date* in it, and an older app reads *The server is newer than this app — update the app when you can*.
3. Record the day the new app is available on each channel: [Profiles](app:/profiles) → **Every workspace (platform owner)** → **App availability** → **Add a receipt**, one receipt per channel, with its evidence. The channels counted are the ones promised under **Platform settings (defaults)** → **Technical**.
4. Read the earliest raise in **App availability**: the day the app became available on the last promised channel, plus the **Support window for older apps**. Until every promised channel has a receipt, the number shows *Not yet due* with the channels still missing.
5. From that day, raise the oldest app the installation accepts, in a migration of its own that first calls `public.app_floor_raise_check(<number>)`. Before that day, or while a promised channel has no receipt, the migration is refused (DKY01) and nothing of it is applied. An app below the new floor shows **This app needs an update** with how to update on its platform; nothing the member entered is lost.

**Good to know**

- An app newer than its server reads *Needs an update: this app needs schema …*. That is the case the server-first order prevents.
- To undo a raise, lower the oldest accepted app again, or remove it, in a new migration: a blocked app works again the next time it starts or comes back to the foreground.
- The release train only reads the installation: it applies no migration and does not change who may publish.
- Never raise the oldest accepted app in the migration that first needs the new app: testers on that installation would be blocked the moment it is applied.

**See also:** [Run your own server](help:user.advanced.own-server) · [App availability](help:user.advanced.app-availability)

<!-- anchor: user.advanced.app-availability -->
### App availability

**Audience:** Operator

You run the installation and record since when each app is available on each channel you promise it on. The day the oldest app accepted may be raised is counted from these receipts.

<!-- image: user-advanced-app-availability -->

**Steps**

1. Open [Profiles](app:/profiles) → **Every workspace (platform owner)** → **App availability**. The top names the promised channels and the support window.
2. When an app is available on a channel, tap **Add a receipt** and enter its **Compatibility number**, the **Channel**, **Available since** (today at the latest, counted in UTC) and the **Evidence**: a store listing, a release page or a served commit.
3. Under each compatibility number, newest first, read its receipts and either *Earliest floor raise* with its date, or *Not yet due* with the promised channels that have no receipt of that number or a newer one.
4. To put a receipt right, tap **Correct** on it: the same form, with its number and channel, records a new receipt that names the one it corrects.

**Good to know**

- Only the platform owner reads and records the receipts.
- The earliest raise is the day an app of that number or a newer one became available on the last promised channel, plus the support window.
- A receipt is never changed or deleted. Of the receipts of one number and channel the latest day counts, so a correction never brings the raise forward.
- The promised channels are the **Technical** settings under **Platform settings (defaults)**. With none promised, no day is computed and a floor-raising migration is always refused.

**See also:** [Release a new version: the server first](help:user.advanced.releases)

<!-- anchor: user.advanced.assistants -->
### Assistants: what they are

**Audience:** Everyone

An AI assistant such as Claude or ChatGPT can check and book things for you in DesKilo. It acts as you, only in the workspaces and for the actions you approve.

<p><img src="images/user-advanced-assistants-policy.en.jpg" width="280"></p>

**Steps**

1. Open [Assistants](app:/assistants). **Where you stand here** lists what is still missing for you: **Google sign-in**, **Identity for assistants**, **Database approval**, **Workspace offer**, **Your role**, **Your consent**, **Server**.
2. Work down the list; each line says who takes the next step.

**Good to know**

- Several people take part: you, the owner or an administrator of the workspace, a database administrator and the installation's operator. No single person can open everything.
- Switching assistants on grants nobody anything by itself.
- Under **Connected assistants** you see what is connected and can **Disconnect** it. **Your assistant use today** counts **Requests**, **Refused**, **Applied** and **Awaiting validation**.

**See also:** [Connect an assistant](help:user.advanced.assistants-connect)

<!-- anchor: user.advanced.assistants-connect -->
### Connect an assistant

**Audience:** Member · Administrator · Owner

You want your assistant to work with your own bookings and account.

**Steps**

1. Open [Connect an assistant](app:/assistants/connect). Under **Before you connect**, every line should say **Done**.
2. Under **Which assistant do you use?**, pick **Claude**, **Claude Code**, **ChatGPT**, **Cursor**, **VS Code** or **Other**. Copy **Your DesKilo address for assistants** into it as the steps show.
3. Sign in when the assistant asks, then pick this workspace and what the assistant may do there.
4. Tap **Test the connection** and ask your assistant: "Using DesKilo, what are my bookings this week?"

**Good to know**

- The assistant itself asks you to approve the workspace and each kind of operation; nothing is chosen for you.
- Connecting needs the **MCP interface** feature in the workspace. If it is off, the screen sends you to Assistants.
- Not working? **Test the connection** says what it still waits for.
- **Disconnect** removes the assistant from every workspace on this database. What it already read is not taken back.
- Where your business gives classes or appointments, your assistant can list them, book one for you (or put you on its waiting list), cancel your booking and list your bookings and passes. It acts only for you, under the same rules as the app: a class not yet open, a full one without a waiting list or one nothing you hold pays for is refused, with the reason. Where a class is joined on request, your assistant can send your request, with a short message if you wish, and withdraw it while it waits; only the business accepts or declines it, never an assistant.
- If you may read the roster or check people in, your assistant can do it for you too: list the classes and appointments of your day, read who is booked in one, check a person in, mark a person as not come and add a walk-in. If you book appointments for clients, it can find a client of yours by name and book an appointment for them. It asks the same rights as the app and gives the same reasons when it refuses. A new client is only made after you confirm it in the app. If you reserve rooms, it can reserve one for you, for the business or for your own work, once you confirm it in the app.

**See also:** [Approvals](help:user.advanced.assistants-approve)

<!-- anchor: user.advanced.assistants-approve -->
### Approvals and confirmations for assistants

**Audience:** Owner · Operator

Assistants are approved in layers, so a person cannot switch one on alone.

**Steps**

1. The workspace owner (or whoever manages integrations) opens [Assistant setup](app:/settings/assistant-setup) and works down it: **Turn assistants on for this workspace**, **Choose what assistants may do**.
2. Each member asks once: **Ask for approval**. A database administrator decides in [Assistant approvals](app:/database/assistant-approvals) with **Approve** or **Reject**.
3. The installation's operator opens [Installation: assistants](app:/installation/assistants) and taps **Turn on for every workspace**. The page also lists **Database administrators** and **Assistant clients**, each **Approved**, **Blocked** or **Waiting for approval**.
4. When an assistant sends a high-impact request, you are asked: **Confirm an assistant request**. **Confirm** lets it send that exact request once; **Decline** does nothing.

**Good to know**

- Approvals and the installation's changes need your second factor.
- Approval expires; the screen tells you the days left and you ask again.
- A confirmed request still follows the workspace's validation rules.
- With no other database administrator, the operator approves access, with a reason, for up to 30 days.
- Under **Caller address**, the operator states which request header names a visitor of the availability search: **Behind Cloudflare**, **Own proxy** or **None**. The per-visitor limit reads only that header; with **None**, only each business's ceiling applies.

**See also:** [What assistants may do](help:user.advanced.assistants-policy)

<!-- anchor: user.advanced.assistants-policy -->
### What assistants may do in a workspace

**Audience:** Owner · Administrator

You decide which services a workspace offers to assistants.

**Steps**

1. Open [Assistant access](app:/settings/assistants).
2. Switch **Offer assistant services** on.
3. Under **Records an assistant may act on**, choose **Own records only** or **Workspace-wide**.
4. Tick the operations, in groups: **Own bookings and account**, **Finances**, **Membership requests**, **Validations**, **Setting up the space**, **Classes, appointments and clients**.
5. Tap **Save**.

**Good to know**

- Operations read like "See free places", "Book a place for you", "Check you in" or "Cancel your bookings that have not started".
- Assistants get minimised answers. **Optional details** lets you allow more; each person still chooses for themselves.
- Assistants already connected only get new services when each person approves again.
- Turn the **MCP interface** feature on in [Features](app:/features) first. It is off by default.
- It is for people who hold the integrations permission; owners always do.

**See also:** [A feature switch](help:user.features.switch)

<!-- anchor: user.advanced.error-reports -->
### Error reports

**Audience:** Operator

You run the installation and want to see what went wrong in the apps signed in to it.

<!-- image: user-advanced-error-reports -->

**Steps**

1. Open [Installation: assistants](app:/installation/assistants).
2. Tap **Error reports**. The newest reports come first.
3. Tap a report to read its stack, redacted by the app. **Older reports** reads the next ones.

**Good to know**

- A report is headed by the name the program gives the part that failed; an older app sends none, and then the kind of error stands there. Below are the kind of error and where in the app it happened, the app version, the platform, the time and its code. It never carries what a person typed, an e-mail address, a person's name or a key.
- **Find a number** shows the report of the number a person read out to you. The same fault within an hour sends one report and keeps its number. A number without a report: the person switched reports off, uses an older app, or the report is no longer kept. If a server function failed, its log has the line too: the request id there begins with the number.
- Only the installation's operator reads them; the businesses on the installation never see them.
- In the settings, **Error reports per person and hour**, **Largest error report** and **Error reports kept for** set how many arrive, how large and for how long. Each person can switch reports off on their device.

**See also:** [Send error reports](help:user.privacy.error-reports)

<!-- anchor: user.advanced.diagnostics -->
### Diagnostics

**Audience:** Operator

You run the installation and want to see, in one place, what went wrong in the apps and where each form's time goes.

**Steps**

1. Open **Places**. As the installation's operator you see **Diagnostics** beside **Create a business**.
2. **Errors** lists the error reports, the newest first, as under Error reports.
3. **Performance** lists the forms opened in the chosen window (the last day, week or two weeks), the slowest first: how often each was opened, how long it usually took to show and how long the slow openings took.
4. Tap a form to see where its time went: the data it loaded, the server calls, the tasks such as a PDF, and the slow frames, each with its total, its slow case and its longest, then the form's longest waits.
5. **Businesses** shows how full the server is: how many businesses it holds of how many it takes, the size of the database, the people with an account and the largest tables. **Change the limit** sets the number and, with **Take new businesses**, closes or opens the server. It asks for your second factor. Below that, **Other servers this server works with** names the servers whose businesses may connect with those here: **Add server** and **Remove server** change the list. **Examples for visitors** lets everybody look around in made-up businesses: [Show made-up businesses to visitors](help:user.advanced.visitors).
6. **Jobs** shows what the server does by itself, when each job last ran and what is stuck: [The jobs of the installation](help:user.advanced.jobs).

**Good to know**

- Timings arrive only from the businesses that turned on **Form timings**, and only from the people whose Privacy switch allows error reports.
- A timing names the form by its address pattern and what it waited for by its name, never an id, a typed value, an e-mail address or a name; the installation cleans them again before keeping them.
- In the settings, **Form timings per person and hour**, **Shortest form timing kept**, **Keep form timings** and **Form timings in one sending** set how many arrive and for how long.
- A server takes 50 businesses until you change the number; a business and its test copy count as one. You get a notice at 80 percent and when the server is full. A lower number or a closed server only stops new businesses: those that are there go on.

**See also:** [Error reports](help:user.advanced.error-reports)

<!-- anchor: user.advanced.jobs -->
### The jobs of the installation

**Audience:** Operator

Your server does part of the work by itself, at set times: payment reminders, invoices that are due, free class places for the waiting list. You want to see that it does, and to know what to do when it does not.

**Steps**

1. Open **Diagnostics**, then **Jobs**. The jobs somebody has to look at stand under **Needs a look**, the others under **Nothing to do**. Each says what it does, when it last ran and, where it keeps count, how many it did. A test business whose chosen date is stuck on a day stands above them; press it to open its page of the date.
2. Find what the job says in this table:

| What it says | What it means | What to do |
|---|---|---|
| **This server does nothing by itself** | The database has no scheduler, the part that starts the jobs at their time. It is called pg_cron. | Switch it on (step 3), then enter the jobs (step 4). |
| **Not scheduled** | The scheduler does not know this job, for example because it was switched on after the server was set up. | Enter the missing jobs (step 4). |
| **Switched off in the scheduler** | Somebody paused the job. | Switch it on again (step 5), unless it was meant. |
| **Late** | No run began for twice the time between two runs. | One job alone: a long run may still be going, look again an hour later. Several jobs: the scheduler stands still, restart the database in its dashboard. |
| **failed and undid everything** | The last run broke off, and nothing it had begun was kept. | The next run tries again. If that one fails too, read the log of the database at the time shown (Supabase dashboard, Logs, Postgres): the full error stands there. |
| **stuck** | The job did all the rest. It tries these records again at every run. | Tap the job: each record shows its kind, the reason and an id to copy. Tell the business what has to be put right. If the reason points to the log, look there at the time of the last run. |
| **Its server function last failed on** | The scheduler handed the work over, and the function on your server answered with a failure. | The next run tries again. If the time moves on with every run, open the log of the server functions (Supabase dashboard, Edge Functions, Logs) and look for the number: the request id of the line begins with it. |
| **Not set up on this server** | The job calls a function of your server, and the address of that function or its secret is missing. This is no fault while nobody uses it. | To use it, follow [the steps for operators](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#the-jobs-of-the-installation). |

3. To switch the scheduler on: Supabase dashboard, Database, Extensions, pg_cron. Every Supabase project has it. On a Postgres server of your own, pg_cron has to be installed and started with the server first. The next runs then do what is due, so reminders and invoices that waited go out.
4. To enter the missing jobs, run this in the SQL editor. It leaves the jobs that are there as they are: `select cron.schedule(j.job, j.schedule, j.command) from public.scheduled_jobs() j where not exists (select 1 from cron.job c where c.jobname = j.job);`
5. To switch paused jobs on again, run this in the SQL editor: `select cron.alter_job(jobid, active := true) from cron.job where jobname like 'deskilo-%' and not active;`

**Good to know**

- The page names no business and no person, only ids. The server refuses it to everybody but its operator.
- Without a scheduler, some of the work is done when somebody opens Finances; the job then says **Done when somebody opens Finances**. The others wait.
- **files found, nothing removed** is no fault: the clean-up only reports the files that belong to no invoice.
- A job with a technical name instead of a sentence comes from a server that is newer than your app. Update the app.
- The check of the server reports the same: **Run the security check** in the app, or `dart run tool/instance.dart doctor` in a terminal.

**See also:** [Diagnostics](help:user.advanced.diagnostics) · [Who does what](help:setup.before.who)

<!-- anchor: user.advanced.visitors -->
### Show made-up businesses to visitors

**Audience:** Operator

Whoever thinks about using DesKilo wants to see a business at work before opening an account. You can let everybody look around in made-up businesses on your server. Visitors see every page, as the owner or as a member, and can change nothing.

**Steps**

1. Make the businesses as test businesses, with invented people only. Every e-mail address in them has to end in `.example`, `.test` or `.invalid`, or in `example.com`, `example.net` or `example.org`. The server refuses a business that holds any other address and says where it stands.
2. Write the file of the scenario. It names the businesses, says in up to five languages what each does, and holds the country, the currency, the time zone and the days. Start from [this example](https://github.com/fdittgen-png/deskilo/blob/master/docs/examples/island-harbour.scenario.json); [the steps for operators](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#examples-for-visitors) explain each line.
3. Open **Diagnostics**, then **Businesses**. Under **Examples for visitors** press **Load a scenario** and choose the file.
4. Under **At rest** put each business to rest, with **Another reason**. Its name has to be the one in the file.
5. Under **Could be shown** press **Show to visitors** at the business, read what it means and confirm.
6. Look at the entry of the business. **Open to visitors since** and a day: visitors get in. **Still closed**: it deals with a business that is not shown, and a bill would name it. Show the businesses listed there too.

**Good to know**

- **Take away** closes a business at once, for visitors inside too. It stays at rest, and you can show it again.
- To change something in a business, wake it under **At rest**. That takes it away from the visitors. Put it to rest and show it again afterwards.
- Under **Visitors** you read how many came on each of the last days. The server keeps no address of them.
- In the settings, **Visits of the examples per day**, **Visits of the examples per visitor and day**, **Minutes a visit of the examples lasts** and **Calls of visitors answered at the same time** keep the server quick for your businesses. With 0 visits per day nobody gets in. **Search engines may list the examples** is off until you switch it on.
- Whoever runs the server cannot be the owner or the member visitors look through.
- Whoever is signed in to your server finds the examples in Me too, under [My places](app:/me/spaces).

**See also:** [Diagnostics](help:user.advanced.diagnostics)

<!-- anchor: user.advanced.recorder -->
### The task recorder and guided tours

**Audience:** Everyone

You want to show someone how a task is done, or be shown. Record the task once, turn it into a guide, and follow it step by step on the real app.

<p><img src="images/user-advanced-wizard.en.jpg" width="280"></p>

**Steps**

1. Open the [Task wizard](app:/task-wizard): in the menu on a wide screen, or under **Help** in [Privacy and account](app:/me/account).
2. **Guides** holds your own guides and the ones that come with the app, such as **Book a place**.
3. **Recordings** lists the tasks you recorded, and **Record a task** starts a new one.
4. **Tools** opens a task file without an account.

**Good to know**

- Everything stays on your device until you export it.
- The task recorder is a feature (**Task recorder**). When it is off, the Task wizard does not appear in the menus.
- You need to be signed in to record or to follow a guide.

**See also:** [Record a task](help:user.advanced.recorder-record) · [Follow a guide](help:user.advanced.guide-play)

<!-- anchor: user.advanced.recorder-record -->
### Record a task

**Audience:** Everyone

You want to capture what you do, so it can become a document or a guide.

<p><img src="images/user-advanced-record.en.jpg" width="280"></p>

**Steps**

1. In the [Task recorder](app:/task-recorder), read **Before you record**.
2. Tap **Start recording**.
3. Do the task as usual, on any screen of the space or of [Me](app:/me).
4. Use the bar that shows **Recording** to **Pause**, **Resume**, **Add a note** or **Stop**.

**Good to know**

- A recording lasts up to 500 steps or 30 minutes, and is deleted from the device after 30 days. A file you exported stays where you saved it. It goes the next time the app starts, not while you look at the list. One that cannot be read stays in the list until you delete it.
- Each step names the screen, the action and what the app answered, such as **Booked** or **Refused**.
- Sign-in, payment, messages and other protected screens leave only a marker.
- If you move to another account or workspace, the recording ends.
- The page of one quote, order, item or bill is recorded as well. The recording says that a quote was open, never which one.

**See also:** [Privacy of recordings](help:user.advanced.recorder-privacy)

<!-- anchor: user.advanced.recorder-review -->
### Review, edit and export a recording

**Audience:** Everyone

You want to check what was captured before you share it.

**Steps**

1. In the [Task wizard](app:/task-wizard), tap a recording under **Recordings**.
2. Read the steps. Tap **Leave out of the export** on any step you do not want; **Put back** brings it back.
3. Look at **What the file will contain**.
4. Choose **Export a file**, **Export a task package** or **Export as Word document**.

**Good to know**

- Leaving a step out changes only the export. The recording on the device is unchanged.
- To read a file from someone else, use **Open a task file** in the [Task workbench](app:/task-workbench). Nothing is uploaded, and no account is needed.
- A damaged file or a file made by a newer version is refused with a plain message.
- **Delete from this device** removes the recording; exported files are not touched.

**See also:** [Make a guide](help:user.advanced.guide-make)

<!-- anchor: user.advanced.guide-make -->
### Make a guide from a recording

**Audience:** Everyone

You want others to follow a task you recorded.

**Steps**

1. In the [Task wizard](app:/task-wizard), tap **Make a guide** beside a recording. Or choose **Add a guide** → **From one of my recordings** or **From a task file or package**.
2. Check the draft. Each step is written as the reader will see it.
3. Give it a name under **Name of the guide**.
4. Tap **Add to my guides**.

**Good to know**

- The guide is kept on your device under **Guides**. A guide can be edited or deleted: **Delete this guide** does not touch its recording.
- A guide takes at most 100 steps. If the recording has more, the app says how many and you choose the ones to take under **Choose the steps**. The recording keeps them all.
- If something was refused and you did it again, the guide asks for it once.
- A step that books waits for the real answer. Nothing is done for the reader.
- **Save the guide** writes it to a file you can hand over.

**See also:** [Edit a guide](help:user.advanced.guide-edit)

<!-- anchor: user.advanced.guide-play -->
### Follow a guide

**Audience:** Everyone

You want to be walked through a task on the real screens.

**Steps**

1. In the [Task wizard](app:/task-wizard), tap **Start the guide** beside one of the guides.
2. A panel shows Step 1 of … and what to do, for instance "Tap “Reserve”." or "Fill in “…”, then leave the field."
3. Tap **Open & highlight** to go to the right screen and see the control marked.
4. Do the step yourself. The guide notices and moves on. For a reading step, tap **Done**.

**Good to know**

- Use **Back** and **Skip**, and open **All steps** to see each one as **To do**, **Waiting**, **Done**, **Acknowledged** or **Skipped**.
- An optional step offers **Skip**; any other says **Go on without this**. You may work in another order: a step the guide did not see happen is **Not seen**, and the end says how many were left out.
- A step that books waits for the answer: **Waiting for the result…**. If it is refused, the guide says what to try; if no answer came, it asks you to check before trying again.
- A step on one record asks you to open it, for instance “Open the quote you mean.”, and its button opens the list. Once it is open, the guide stays on it.
- If you typed something that is not saved, the guide asks before it opens another page.
- **Stop the guide** ends it. Nothing is undone.
- The guide belongs to the workspace in which you did its first step there. In another one it pauses and names both; go back and tap **Resume**. It also pauses when the account changes or the task recorder is turned off.

**See also:** [The circle menu](help:user.advanced.guide-circle)

<!-- anchor: user.advanced.guide-circle -->
### The circle menu

**Audience:** Everyone

You need the whole screen to work, but want the guide close by. Minimise it.

**Steps**

1. In the guide panel, tap **Minimise the guide**. It shrinks to a small circle.
2. Tap the circle for a menu: Show the guide (step … of …), **Open & highlight**, a button to the step's page, **Done**, **Skip**, **Back**, **Resume** and **Stop the guide**.
3. Pick **Show the guide** to open the panel again.

**Good to know**

- The menu only offers what makes sense now: **Resume** only while paused, **Done** only for a reading step.
- The panel's **Close** hides it; the guide itself stays where it was.
- Open & highlight takes you to the page of the step and points at the control; the page button takes you to the page only.

**See also:** [Follow a guide](help:user.advanced.guide-play)

<!-- anchor: user.advanced.guide-edit -->
### Edit or repair a guide

**Audience:** Everyone

A guide reads badly, or a step points to the wrong page. Fix it in the draft.

**Steps**

1. In the [Task wizard](app:/task-wizard), tap **Edit** beside your guide.
2. On a step, tap **Write the words** and type your own text.
3. Under **Step destination**, choose the page the step refers to. Tap **Open & highlight** to check.
4. Use the buttons on a step to move it up or down, add a note below, join it with the next step or delete it. Under **If it is refused**, write what the reader should do then. **Undo** takes the last change back.
5. Switch **The reader may skip it** on for a step that is optional.
6. Tap **Save the changes**.

**Good to know**

- Leaving with changes asks first. **Start the guide** and **Open & highlight** keep your changes: the [Task wizard](app:/task-wizard) lists them under **Not kept yet**. Closing the app loses them, so tap **Save the changes** when you are done.
- A step marked **An instruction still to be written** needs your words. **A step the recorder cannot describe** and **Do this step yourself** are done by the reader.
- Steps on protected screens, such as payment, ask the reader to do them alone.
- You cannot make a guide expect an outcome its action does not have; that part is fixed.
- A guide that names steps this version does not know can be read, not followed.

**See also:** [Make a guide](help:user.advanced.guide-make)

<!-- anchor: user.advanced.recorder-privacy -->
### What a recording keeps

**Audience:** Everyone

You want to know exactly what leaves nothing behind.

**Steps**

1. Open the [Task recorder](app:/task-recorder).
2. Read **Before you record**.
3. Leave **Capture values (for issue reports)** off unless a developer asked for it.

**Good to know**

- Normally a recording never keeps what you type, names, amounts, messages, codes or passwords.
- With **Capture values** on, it also keeps what you type and choose, so a developer can reproduce a problem. Passwords, payment details, e-mail addresses and phone numbers are still never kept. Exporting it asks **This recording contains values**.
- Nothing is uploaded: you decide what to export.
- Share a file only with people who should see what you entered.

**See also:** [Record a task](help:user.advanced.recorder-record)

<!-- anchor: user.advanced.demo -->
### The demo workspace

**Audience:** Everyone

You want to look around before you commit. The demo is an invented space, open to anybody, without an account.

**Steps**

1. On the sign-in screen, tap **Explore the demo workspace**.
2. Read the short note, then tap **Start exploring**.
3. Tap **View as** in the strip at the top: the four viewpoints unfold, **The owner**, **An administrator**, **A member** and **The kiosk tablet**, the current one marked. Pick one to see the same space through it.
4. Tap **Reset the demo** and confirm to bring it back as it started (what you did there is lost), or tap **Leave the demo**.

**Good to know**

- Everything is invented: people, bookings and bills. Nothing reaches a real workspace and nothing leaves your device.
- A banner reads **Demo** on every screen.
- Closing the app forgets the session.
- The offer only shows when the **The demo workspace** feature is on.

**See also:** [Filming mode](help:user.advanced.filming)

<!-- anchor: user.advanced.filming -->
### Filming mode

**Audience:** Owner

You must show your real space — in a video, a picture or a talk — without showing its members.

**Steps**

1. Open [Features](app:/features) and search **Filming mode**.
2. Switch it on. A banner reads **Filming mode — invented people** on every screen.
3. Film. When you are done, switch it off again.

**Good to know**

- Every name, e-mail, telephone number, address and photograph becomes an invented person, the same one everywhere. The plan, the bookings and the figures stay real.
- While it is on, identity forms refuse to save, so invented details cannot overwrite real ones.
- It cannot hide what someone typed, such as a message or a seat label. Read the screen before you film.
- For a picture that does not need to be of this space, use [the demo](help:user.advanced.demo).

**See also:** [A feature switch](help:user.features.switch)

<!-- anchor: user.advanced.platforms -->
### DesKilo on your devices

**Audience:** Everyone

You want to use DesKilo where you work. The same account and the same data follow you.

**Steps**

1. **Android:** join the closed test on Google Play.
2. iPhone and iPad: join the beta through TestFlight.
3. **Computer:** a macOS disk image or a **Windows** installer from the releases page; or just open the web app.
4. **Browser:** open the address your workspace publishes. Nothing to install.

**Good to know**

- A desk booked on a phone shows in a browser tab a moment later.
- The macOS disk image from the releases page is signed and notarised by Apple; open it as usual.
- The Windows installer is not signed: Windows SmartScreen warns about an unknown publisher; choose More info, then Run anyway.
- Reading a chair tag works in Chromium browsers on Android (HTTPS and a tap needed); the Android and iPhone apps read tags directly.
- A Google-free build, without cloud push, is prepared for F-Droid; whether it can be installed from F-Droid yet is stated on the [F-Droid status page](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/fdroid.md#status). On it, notifications are local and the inbox is the source of truth.
- Updates arrive through the channel you installed from: Google Play, TestFlight, the releases page, or reloading the web app.

**See also:** [Your badge](help:user.profile.settings.badge)

<!-- anchor: user.advanced.support -->
### Support details

**Audience:** Everyone

You contact support and want to send what helps them, without exposing anything private.

<p><img src="images/user-advanced-support.en.jpg" width="280"></p>

**Steps**

1. Open [Help](app:/help) and tap the support icon (**Support details**).
2. Choose **Last hour** or **Last 24 hours**.
3. Tap **Prepare preview** and read what it holds: Preview: … bytes.
4. Tap **Save**, then send the file.

**Good to know**

- Only bounded event counts and known checks are included. Identities, server addresses, credentials, business records and raw logs are excluded.
- A shared file cannot be revoked.
- If the context changed, the screen asks you to prepare a new preview.
- An operator can run `doctor --support-json` for the server side.

**See also:** [When something does not work](help:user.advanced.troubleshooting)

<!-- anchor: user.advanced.troubleshooting -->
### When something does not work

**Audience:** Everyone

Something looks wrong. Try these, in order.

**Steps**

1. Look for a message on the screen; most say what to do. "Something went wrong. Please try again." is worth one retry.
2. Check you are on the side you think: **Open** or **Open test business** in [My places](app:/me/spaces).
3. Check [Features](app:/features): a function missing from the menu is usually a feature that is off. Only an owner can change it.
4. Check the server under [Your own server](help:user.backend.server): **This device uses** names it.
5. Prepare [Support details](help:user.advanced.support) and send them.

**Good to know**

- What you see depends on your role: a missing screen may be a permission. Ask your owner.
- Administrators can switch on **Developer mode** under **Advanced** in [Settings](app:/settings). It adds a [Developer](app:/developer) screen where **Export trace** and **Clear trace** help support. It applies to every member of the workspace.
- You can also report a bug from the app's About section: **Report a bug / suggest a feature**.
- A guide stuck on **Waiting for the result…** means no answer arrived: check the result before retrying.

**See also:** [Support details](help:user.advanced.support)

<!-- anchor: user.advanced.glossary -->
### The app's words

**Audience:** Everyone

The words you meet most, and what they mean here.

| Word | What it means |
|---|---|
| **Workspace** (also called a space) | A place run by a community: its plan, members, rules and money. You can belong to several. |
| **Me** | Your own account: profile, messages, spaces and settings, across all your spaces. |
| **Plan** | Either the floor plan you book from, or a membership plan — see **Members & plans**. |
| **Level** | A floor or zone of the plan. A level can be reserved as a whole when the feature is on. |
| **Desk** | A bookable place. Offices and rooms group desks. |
| **Half-day** | The unit bookings and subscriptions are counted in. |
| **Validation** | A rule saying an action needs one or more confirmations before it counts. |
| **Events** | The feed of what happened, with decisions waiting for you on top. |
| **Kiosk** | A shared tablet at the door where people check in with a badge. |
| **Feature** | A function the owner switches on or off for the whole space. |
| **Role** | What a person may do in a space. Permissions are set per role. |
| **Environment** | The test side or the real side of a space. |
| **Twin** | The other side of a pair. |
| **Deployment** | Moving configuration from one side of a pair to the other. |
| **Assistant** | An AI tool connected to your account, acting only as you allow. |
| **Operator** | The person who runs the installation the app talks to. |

**Good to know**

- Owners can change the words a space uses under **Wording**; the app then shows the space's own.

**See also:** [Wording](help:user.workspace.settings.wording)

<!-- anchor: user.advanced.accessibility -->
### Accessibility and keyboard

**Audience:** Everyone

You want the app to suit how you work.

**Steps**

1. Pick a look under [Settings](app:/settings): **Theme**, **Language**, **Numbers & dates**.
2. For calmer screens, turn on your device's reduced-motion setting.
3. On a computer, press Escape in a wizard to step back.

**Good to know**

- The device's reduced-motion setting always wins over the **Interface animations** feature; an owner can also switch that feature off.
- Leaving a wizard with unsaved changes asks first: **Keep editing** or **Discard**.
- Controls carry text labels, so a screen reader announces them.
- On the web and on a computer, a wide window shows the menu beside the content.

**See also:** [Theme](help:user.profile.settings.theme) · [App language](help:user.profile.settings.language)

<!-- anchor: user.advanced.help -->
### Where to get more help

**Audience:** Everyone

You are stuck on one field or one screen.

**Steps**

1. Tap the **?** next to a field: the guide opens at that field.
2. Open [Help](app:/help) for the whole guide; **Contents** jumps to a chapter.
3. Tips on a screen can be dismissed with **Dismiss hint**; **Next tip** and **Previous tip** page through them, **Learn more** opens the guide.
4. To see dismissed hints again, use **Show help hints again** in your settings.

**Good to know**

- The guide works offline, in your language.
- Your administrator can answer questions about your space; Support details help when it is the app.

**See also:** [Restore the hints](help:user.profile.settings.restore-hints) · [Support details](help:user.advanced.support)
