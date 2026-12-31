<div align="center">

<img src="web/icons/Icon-192.png" width="64" alt="">

<h1>DesKilo</h1>

<strong>Independent businesses. Connected people.</strong>

<p>DesKilo is an open-source ERP for freelancers, shops, studios and multi-site organizations.</p>
<p>Manage bookings, sales and invoicing in your business workspace.<br>Keep your own calendar, memberships and conversations together in <strong>Me Space</strong>.</p>

<p><a href="https://fdittgen-png.github.io/deskilo/"><img src="https://img.shields.io/badge/Explore_the_demo-D32F2F?style=for-the-badge" alt="Try the live demo"></a></p>

<p><a href="https://fdittgen-png.github.io/deskilo/welcome/">Product tour</a> &nbsp; · &nbsp; <a href="#the-studio-network">Explore the network</a> &nbsp; · &nbsp; <a href="#documentation">Guides</a> &nbsp; · &nbsp; <a href="#development">Developers</a></p>

<a href="https://fdittgen-png.github.io/deskilo/"><img src="docs/readme/screens.jpg" width="100%" alt="Four screens from Atelier du Marché showing personal workspaces, desk availability, approvals and a monthly statement"></a>

<sub>Atelier du Marché &nbsp; / &nbsp; Sample workspace with fictional data &nbsp; · &nbsp; Internal tests · sneak preview on the web · public beta on 29 March 2027</sub>

</div>

<a name="the-studio-network"></a>

## <img src="web/icons/Icon-192.png" width="20" height="20" alt=""> The studio network

**Willow Yoga is a fictional business that runs yoga classes.** Its team uses a DesKilo **workspace** to schedule teachers, manage rooms, track bookings and order equipment. A shop, a supplier or a freelancer can run their own workspace too.

**Me Space is personal.** Léa uses hers to book a class. Sam uses a separate Me Space to see teaching commitments and desk reservations across businesses. Each person has one calendar, and each business controls access to its own records.

[![Willow Yoga runs a class. Léa books it, Sam teaches it and invoices the studio, and a vendor supplies mats.](docs/readme/network.svg)](https://deskilo-studio-network.lively-yak-9409.chatgpt.site)

<img src="docs/readme/icon-network.svg" width="21" alt=""> &nbsp;**[Explore the live network →](https://deskilo-studio-network.lively-yak-9409.chatgpt.site)** · Choose **Sam · Teacher** to follow a day across two businesses. Select **Willow Yoga** to see the same class from the studio’s side, or choose **Play the story** for the guided tour.

<img src="docs/readme/icon-plan.svg" width="21" alt=""> &nbsp; **One booking, two views**<br>
Léa sees **Evening yoga · 18:00 · Confirmed** in Me Space. Willow sees **1 booked · 11 places left** in its workspace.

<img src="docs/readme/icon-roles.svg" width="21" alt=""> &nbsp; **One teacher, two businesses**<br>
Sam sees a 09:00 desk reservation at North Desk and the 18:00 class at Willow in one calendar. North Desk sees the desk reservation. The class list stays with Willow.

<img src="docs/readme/icon-wallet.svg" width="21" alt=""> &nbsp; **One person, separate responsibilities**<br>
After class, Sam switches to the Sam Yoga freelance workspace to invoice Willow. The studio records the supplier bill. Sam can teach at Willow without access to its accounts.

[Meet the demo businesses →](docs/wiki/Me-Space-and-Organisations.md)

<a name="deskilo-by-industry"></a>

## <img src="web/icons/Icon-192.png" width="20" height="20" alt=""> DesKilo by industry

| Business | Everyday work |
| --- | --- |
| <img src="docs/readme/icon-documents.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Freelancers** | Organize projects, schedule client work and issue invoices. |
| <img src="docs/readme/icon-roles.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Studios, schools and practices** | Schedule classes and appointments, assign rooms and manage memberships. |
| <img src="docs/readme/icon-plan.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Coworking and rentals** | Manage desks, rooms and parking with floor plans, recurring bookings and check-in. |
| <img src="docs/readme/icon-kiosk.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Shops and grocery stores** | Receive stock, track lots and expiry dates, run a till and print receipts. |
| <img src="docs/readme/icon-heart.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Associations** | Manage subscriptions, assign approval roles and review past decisions. |
| <img src="docs/readme/icon-globe.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Multi-site organizations** | Configure sites in different countries with local resources, opening hours and currencies. |

<details>
<summary><strong>Business processes, integrations and hardware</strong></summary>

<img src="docs/readme/icon-wallet.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Sales and finance** — Manage orders, promotions, payments, supplier bills, VAT, credit notes and accounting exports. Customize document layouts.

<img src="docs/readme/icon-kiosk.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Stock and checkout** — Handle purchase orders, transfers, stock counts and replenishment. Use barcode, NFC or RFID tracking, offline cash sales and network receipt printers.

<img src="docs/readme/icon-tune.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Configuration** — Choose processes, maintain reference data, configure permissions and import or export settings.

<img src="docs/readme/icon-network.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Connected devices** — Pair equipment and configure kiosks. Validate ESP32 firmware and Wi-Fi price tags on the target hardware.

<img src="docs/readme/icon-rocket.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Automation** — Connect MCP or WebMCP assistants and configure notifications and analytics.


Availability depends on workspace settings, hardware and connected services. See the [process catalogue](docs/design/process-catalogue.md) and [capability evidence](docs/product/CAPABILITIES.md).

</details>

<a name="configure-your-erp-in-the-app"></a>

## <img src="web/icons/Icon-192.png" width="20" height="20" alt=""> Configure your ERP in the app

<img src="docs/readme/icon-documents.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Start with a template**

Choose a template and DesKilo automatically configures your workspace. You can then adjust the settings to fit your business.

Save your own configuration as a reusable template. Keep it private or share it with the community so others can start with a setup that already works for a business like theirs.

<img src="docs/readme/icon-tune.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Let the configurator guide you**

Use short explanations to decide which features fit your business. Open the relevant documentation for details or jump to the same step in a demo workspace to see how it works before changing your own setup.

<img src="docs/readme/icon-roles.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Choose when to enable new features**

New optional features arrive unchecked. Review their maturity (**Unreviewed**, **Alpha**, **Beta** or **Stable**) before enabling them. Where available, the number of active production workspaces using a feature gives you a separate measure of adoption.

<a name="test-changes-before-going-live"></a>

## <img src="web/icons/Icon-192.png" width="20" height="20" alt=""> Test changes before going live

Test a change against your production settings and master data in a paired development workspace. The entire process runs in DesKilo, with no separate development tools to install.

1. **Prepare the test workspace (DEV).** Open **Settings → Governance → Deployment** in DEV. Select configuration, master data or reports and choose **Pull from PROD**. Preview the changes and confirm.
2. **Validate the workflow.** For example, change a booking rule in DEV and make a test reservation to check what a member sees.
3. **Apply the change in production (PROD).** Open Deployment in PROD, choose **Pull from DEV** and review the proposed changes. Confirm to apply them. The deployment journal lets you roll back the latest deployment.

<details>
<summary><strong>Permissions and data boundaries</strong></summary>

Deployment requires paired workspaces, the Deployments feature and the appropriate permissions. Owners can grant separate permissions for DEV and PROD. Deployments exclude members, bookings, invoices, payments, events, badge tags and credentials.

[Read the deployment guide](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/en.html#user.advanced.deploy)

</details>

<a name="privacy-and-ownership"></a>

## <img src="web/icons/Icon-192.png" width="20" height="20" alt=""> Privacy and ownership

<img src="docs/readme/icon-server.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Businesses choose where their data lives.** Use the shared server operated by Florian DITTGEN or connect your own Supabase instance under **Settings → Advanced → Server**. Owners decide whether to list their business in the shared directory and can withdraw it at any time.

<img src="docs/readme/icon-globe.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**People choose what they share.** Me Space brings connected workspaces together while keeping their permissions separate. By default, people who share a workspace can see your name and photo and start a conversation. Your contact details, bio, profession and online presence stay hidden until you share them.

<img src="docs/readme/icon-chat.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Conversations are private to participants in the app.** Workspace administrators have no special access to messages. Messages are not end-to-end encrypted, so server operators can access stored content. Read the [privacy policy](PRIVACY.md) for details.

<details>
<summary><b>Privacy, push notifications and costs</b></summary>

<br>

The code includes workspace-scoped server permissions, personal-data export and deletion flows, and access-log features. Hosting location, access management, retention and backups depend on the operator's setup. These controls support privacy-conscious operation; compliance depends on how the instance is configured and used.

Store builds use Firebase Cloud Messaging for push notifications. A separate build without Google services is prepared for F-Droid; whether it is published there yet is stated in one place, the [F-Droid status](docs/guides/fdroid.md#status). See the [privacy policy](https://fdittgen-png.github.io/deskilo/privacy.html) for the project's published data-handling information.

The software is free and stays free: there is no software license fee. Hosting by the author, the reference deployment included, is free for everyone until 31 December 2027. From 1 January 2028 it stays free up to five active subscribers (eight for nonprofits) and is paid above that (planned: from €29 a month on the shared server, from €79 on an isolated project); running your own instance never has a fee. Customisations, including exclusive features, can be commissioned from the author. Your own hosting, payment processing and other external services may have their own costs. The shared directory on the reference deployment is run by one person on a best-effort basis: if you need guarantees about availability or data location, run your own instance.

</details>

<a name="get-started"></a>

## <img src="web/icons/Icon-192.png" width="20" height="20" alt=""> Get started

1. **[Open the web app](https://fdittgen-png.github.io/deskilo/)** and choose **Explore the demo workspace**. Try a booking with fictional data before signing in.
2. **[Set up your business](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-en.html)** in the live app. Use the [configurator](#configure-your-erp-in-the-app) to choose a template or set up your sites, resources and roles manually.
3. **Invite a colleague** by QR code or workspace ID. Walk through a booking or sale together and check what each role can see.

| Platform | Status |
|---|---|
| **Web** | [Open DesKilo](https://fdittgen-png.github.io/deskilo/) · Sneak preview: local demo or signed-in workspace |
| **Android** | [Closed test](https://play.google.com/apps/testing/de.deskilo.app) on Google Play; access depends on tester enrollment. |
| **iPhone / iPad** | [Internal tests through TestFlight](https://testflight.apple.com/join/RgFX9zBe). |
| **macOS · Windows** | Build and release workflows are included; installers are attached to [releases](https://github.com/fdittgen-png/deskilo/releases). |

**DesKilo is in internal tests; the public beta starts on 29 March 2027.** Until then the web app is open as a sneak preview: it is early, but anyone can look at where the app stands today. Pilot your workflows before relying on them in production.

<details>
<summary><strong>Planning a pilot</strong></summary>

| Area | What to verify |
| --- | --- |
| Billing | Check membership rules, balances, invoices and reconciliation against your records. |
| Payments | Test checkout and reconciliation with your provider. Automated tests use a local provider simulation. |
| Accounting | Confirm that your provider accepts electronic invoices and your accounting system imports the exports. DesKilo makes no certification claim. |
| Operations | Assign responsibility for updates, backups and recovery. Test a restore. |

</details>

<a name="documentation"></a>

## <img src="web/icons/Icon-192.png" width="20" height="20" alt=""> Documentation

<img src="docs/readme/icon-plan.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**User guide** · [English](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/en.html) · [Français](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/fr.html) · [Deutsch](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/de.html) · [Español](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/es.html) · [Italiano](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/it.html)

<img src="docs/readme/icon-tune.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Setup guide** · [English](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-en.html) · [Français](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-fr.html) · [Deutsch](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-de.html) · [Español](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-es.html) · [Italiano](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-it.html)

| Audience | Guides |
| --- | --- |
| Business owners | [Product specification](docs/SPECIFICATION.md) · [Capabilities and evidence](docs/product/CAPABILITIES.md) · [Country coverage](docs/domain/COUNTRY_COVERAGE.md) |
| Operators | [Operations and recovery](docs/guides/OPERATIONS.md) · [Releasing](docs/guides/RELEASING.md) · [F-Droid](docs/guides/fdroid.md) |
| Developers | [Implementation](docs/wiki/Implementation.md) · [Technical reference](docs/wiki/Technical-Reference.md) · [Adding a country](docs/guides/ADDING_A_COUNTRY.md) |
| Architects | [Architecture](docs/wiki/Architecture.md) · [Decision records](docs/decisions/) |

[Browse the project wiki](https://github.com/fdittgen-png/deskilo/wiki)

<a name="development"></a>

## <img src="web/icons/Icon-192.png" width="20" height="20" alt=""> Development

A working deployment needs the **full Supabase backend**: PostgreSQL and migrations, Auth, Storage, Realtime and the required Edge Functions. Authentication redirects, service credentials and backups also need configuration.

1. Read [How to run your own server](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/en.html#user.backend.how) in the user guide for the in-app wizard and how to point the app at your instance, and the [setup guide](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/guide/setup-en.html) for what to decide first. The reference deployment uses hosted Supabase; operating the Supabase platform itself is a separate infrastructure task.
2. Follow [Building & running](docs/wiki/Implementation.md#building--running) for the pinned Flutter setup, localization/code generation and platform build instructions.
3. Connect the client to your instance, configure the workspace, and follow the [operations guide](docs/guides/OPERATIONS.md) for health checks, backup, restore and upgrades.

For a local development backend, the repository supports the Supabase CLI workflow described in [Backend / migrations](docs/wiki/Implementation.md#backend--migrations). Review the [release guide](docs/guides/RELEASING.md) when distributing builds.

<details>
<summary><b>Engineering approach</b></summary>

<br>

The client is organized by feature and uses **Flutter/Dart, Riverpod, Freezed, GoRouter and Material 3**. Supabase supplies Auth, PostgreSQL, Storage and Realtime; Edge Functions handle server-side integrations. A shared client keeps the mobile, browser and desktop experiences in one codebase, while platform capabilities and distribution still require their own validation.

PostgreSQL carries core authorization and consistency rules, including booking conflict protection and financial invariants. This gives concurrent clients a shared source of truth and makes the database part of the application that must be tested and upgraded with care.

The [quality workflow](.github/workflows/quality.yml) is configured to exercise:

- Flutter analysis, tests, localization checks and coverage;
- architecture, accessibility and security checks;
- migration replay onto a fresh database and PostgreSQL authorization/invariant tests;
- competing booking requests, financial reconciliation and webhook idempotency;
- a database backup/restore drill.

The test inventory (`dart run tool/test_inventory.dart`, published with every CI run), [domain invariants](docs/domain/INVARIANTS.md), [ways out to other servers](docs/domain/WAYS_OUT.md) and [architecture decisions](docs/decisions/) make that work inspectable. Check the latest CI run for actual results on the current commit.

</details>

<a name="contribute"></a>

## <img src="web/icons/Icon-192.png" width="20" height="20" alt=""> Contribute

<img src="docs/readme/icon-heart.svg" width="21" height="21" align="absmiddle" alt=""> &nbsp;**Share a workspace template.** Help others find the right setup by describing who your template is for and which workflows it supports.

Test a workflow, translate a guide or [report an issue](https://github.com/fdittgen-png/deskilo/issues). Include the platform, app version, steps and expected result, with personal data removed.

Before opening a pull request, read the [contribution guide](CONTRIBUTING.md) and [project rules](docs/AGENT_RULES.md).

[Roadmap](https://github.com/fdittgen-png/deskilo/issues?q=is%3Aissue+is%3Aopen+label%3Aepic) · [Quality checks](https://github.com/fdittgen-png/deskilo/actions/workflows/quality.yml) · [Release history](https://github.com/fdittgen-png/deskilo/releases) · [Sibling project · Sparkilo](https://github.com/fdittgen-png/tankstellen)

<a name="license"></a>

## <img src="web/icons/Icon-192.png" width="20" height="20" alt=""> License

Project-owned documentation is licensed under the same terms as the app; see [Documentation license](DOCUMENTATION-LICENSE.md) for scope and third-party notices.

[AGPL-3.0-or-later](LICENSE) © 2026 Florian DITTGEN. **Anyone who uses, modifies or redistributes the code must credit the author** — keep the copyright notices and show *"Based on DesKilo by Florian DITTGEN"* in the app's legal notices ([additional term, AGPL §7(b)](LICENSE-EXCEPTIONS.md#5-credit-the-author-additional-term-agpl-7b)). It comes with an [app-store exception](LICENSE-EXCEPTIONS.md), a [commercial licence](COMMERCIAL-LICENCE.md) for companies that would rather not publish their changes, and a [trademark policy](TRADEMARK.md) for the name. Free for associations, collectives and individuals; a for-profit company that modifies it either publishes its changes or buys a commercial licence.
