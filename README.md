<div align="center">

<img src="web/icons/Icon-192.png" width="64" alt="">

<h1>DesKilo</h1>

<strong>Independent businesses. Connected people.</strong>

<p>Open-source ERP for freelancers, shops, studios and multi-site organizations.<br>
Run your business in a workspace. Bring your bookings, memberships and messages together in Me Space.</p>

<p><a href="https://fdittgen-png.github.io/deskilo/"><img src="https://img.shields.io/badge/Try_the_live_demo-D32F2F?style=for-the-badge" alt="Try the live demo"></a></p>

<p><a href="https://fdittgen-png.github.io/deskilo/welcome/">Product tour</a> &nbsp; · &nbsp; <a href="#get-started">Get started</a> &nbsp; · &nbsp; <a href="#documentation">Guides</a> &nbsp; · &nbsp; <a href="#development">Developers</a></p>

<a href="https://fdittgen-png.github.io/deskilo/"><img src="docs/readme/screens.jpg" width="100%" alt="Four screens from Atelier du Marché showing personal workspaces, desk availability, approvals and a monthly statement"></a>

<sub>Atelier du Marché &nbsp; / &nbsp; Sample workspace with fictional data &nbsp; · &nbsp; Public beta</sub>

</div>

## One day with DesKilo

**Morning · Book a desk**<br>
A freelance teacher finds a free desk on a coworking floor plan. The booking appears in Me Space alongside the afternoon’s classes.

**Afternoon · Teach a class**<br>
The studio manages the room, schedule and memberships in its workspace. The teacher can see the session without needing access to the studio’s finances.

**Evening · Invoice a client**<br>
The teacher switches to their own business to invoice a client. The studio, coworking space and freelancer each keep their own records.

[Explore the businesses in the demo →](docs/wiki/Me-Space-and-Organisations.md)

## Configure your ERP in the app

**Start with a template**

Choose a template and DesKilo automatically configures your workspace. You can then adjust the settings to fit your business.

Save your own configuration as a reusable template. Keep it private or share it with the community so others can start with a setup that already works for a business like theirs.

**Let the configurator guide you**

Use short explanations to decide which features fit your business. Open the relevant documentation for details or jump to the same step in a demo workspace to see how it works before changing your own setup.

**Choose when to enable new features**

New optional features arrive unchecked. Review each feature’s maturity (**Unreviewed**, **Alpha**, **Beta** or **Stable**) before enabling it. When adoption figures are available, check how many active production workspaces have enabled the feature. That count measures adoption, while the maturity label reflects validation.

## Test changes before going live

DesKilo pairs your production workspace (**PROD**) with a test workspace (**DEV**). You can try changes at any time, entirely in the app. No separate development tools or local installation are required.

1. **Prepare DEV.** Open **Settings → Governance → Deployment** in DEV. Select configuration, master data or reports and choose **Pull from PROD**. Preview the changes and confirm.
2. **Validate the workflow.** For example, change a booking rule in DEV and make a test reservation to check what a member sees.
3. **Deploy from PROD.** Open Deployment in PROD, choose **Pull from DEV** and review the proposed changes. Confirm to apply them. The deployment journal lets you roll back the latest deployment.

<details>
<summary><strong>Permissions and data boundaries</strong></summary>

Deployment requires paired workspaces, the Deployments feature and the appropriate permissions. Owners can grant separate permissions for DEV and PROD. Deployments exclude members, bookings, invoices, payments, events, badge tags and credentials.

[Read the deployment guide](https://fdittgen-png.github.io/deskilo/guide/en.html#user.advanced.deploy)

</details>

## Inside a workspace

| Business | Everyday work |
| --- | --- |
| **Freelancers** | Organize projects, schedule client work and issue invoices. |
| **Studios, schools and practices** | Schedule classes and appointments, assign rooms and manage memberships. |
| **Coworking and rentals** | Manage desks, rooms and parking with floor plans, recurring bookings and check-in. |
| **Shops and grocery stores** | Receive stock, track lots and expiry dates, run a till and print receipts. |
| **Associations** | Manage subscriptions, assign approval roles and review past decisions. |
| **Multi-site organizations** | Configure sites in different countries with local resources, opening hours and currencies. |

<details>
<summary><strong>Business processes, integrations and hardware</strong></summary>

- **Sales and finance** — Manage orders, promotions, payments, supplier bills, VAT, credit notes and accounting exports. Customize document layouts.
- **Stock and checkout** — Handle purchase orders, transfers, stock counts and replenishment. Use barcode, NFC or RFID tracking, offline cash sales and network receipt printers.
- **Configuration** — Choose processes, maintain reference data, configure permissions and import or export settings.
- **Connected devices** — Pair equipment and configure kiosks. Validate ESP32 firmware and Wi-Fi price tags on the target hardware.
- **Automation** — Connect MCP or WebMCP assistants and configure notifications and analytics.

Availability depends on workspace settings, hardware and connected services. See the [process catalogue](docs/design/process-catalogue.md) and [capability evidence](docs/product/CAPABILITIES.md).

</details>

## Privacy and ownership

**Businesses choose where their data lives.** Use the shared server operated by Florian DITTGEN or connect your own Supabase instance under **Settings → Advanced → Server**. Owners decide whether to list their business in the shared directory and can withdraw it at any time.

**People choose what they share.** Me Space brings connected workspaces together while keeping their permissions separate. By default, people who share a workspace can see your name and photo and start a conversation. Your contact details, bio, profession and online presence stay hidden until you share them.

**Conversations are private to participants in the app.** Workspace administrators have no special access to messages. Messages are not end-to-end encrypted, so server operators can access stored content. Read the [privacy policy](PRIVACY.md) for details.

<details>
<summary><b>Privacy, push notifications and costs</b></summary>

<br>

The code includes workspace-scoped server permissions, personal-data export and deletion flows, and access-log features. Hosting location, access management, retention and backups depend on the operator's setup. These controls support privacy-conscious operation; compliance depends on how the instance is configured and used.

Store builds use Firebase Cloud Messaging for push notifications. A separate build without Google services is prepared for F-Droid; whether it is published there yet is stated in one place, the [F-Droid status](docs/guides/fdroid.md#status). See the [privacy policy](https://fdittgen-png.github.io/deskilo/privacy.html) for the project's published data-handling information.

The software is free and stays free: there is no software license fee. Hosting by the author, the reference deployment included, is free for everyone until 31 December 2027. From 1 January 2028 it stays free up to five active subscribers (eight for nonprofits) and is paid above that (planned: from €29 a month on the shared server, from €79 on an isolated project); running your own instance never has a fee. Customisations, including exclusive features, can be commissioned from the author. Your own hosting, payment processing and other external services may have their own costs. The shared directory on the reference deployment is run by one person on a best-effort basis: if you need guarantees about availability or data location, run your own instance.

</details>

## Get started

1. **[Open the web app](https://fdittgen-png.github.io/deskilo/)** and choose **Explore the demo workspace**. Try a booking with fictional data before signing in.
2. **[Set up your business](https://fdittgen-png.github.io/deskilo/guide/setup-en.html)** in the live app. Use the [configurator](#configure-your-erp-in-the-app) to choose a template or set up your sites, resources and roles manually.
3. **Invite a colleague** by QR code or workspace ID. Walk through a booking or sale together and check what each role can see.

| Platform | Status |
|---|---|
| **Web** | [Open DesKilo](https://fdittgen-png.github.io/deskilo/) · Local demo or signed-in workspace |
| **Android** | [Closed test](https://play.google.com/apps/testing/de.deskilo.app) on Google Play; access depends on tester enrollment. |
| **iPhone / iPad** | [Public beta through TestFlight](https://testflight.apple.com/join/RgFX9zBe). |
| **macOS · Windows** | Build and release workflows are included; installers are attached to [releases](https://github.com/fdittgen-png/deskilo/releases). |

**DesKilo is in beta.** Pilot your workflows before relying on them in production.

<details>
<summary><strong>Planning a pilot</strong></summary>

| Area | What to verify |
| --- | --- |
| Billing | Check membership rules, balances, invoices and reconciliation against your records. |
| Payments | Test checkout and reconciliation with your provider. Automated tests use a local provider simulation. |
| Accounting | Confirm that your provider accepts electronic invoices and your accounting system imports the exports. DesKilo makes no certification claim. |
| Operations | Assign responsibility for updates, backups and recovery. Test a restore. |

</details>

## Documentation

**User guide** · [English](https://fdittgen-png.github.io/deskilo/guide/en.html) · [Français](https://fdittgen-png.github.io/deskilo/guide/fr.html) · [Deutsch](https://fdittgen-png.github.io/deskilo/guide/de.html) · [Español](https://fdittgen-png.github.io/deskilo/guide/es.html) · [Italiano](https://fdittgen-png.github.io/deskilo/guide/it.html)

**Setup guide** · [English](https://fdittgen-png.github.io/deskilo/guide/setup-en.html) · [Français](https://fdittgen-png.github.io/deskilo/guide/setup-fr.html) · [Deutsch](https://fdittgen-png.github.io/deskilo/guide/setup-de.html) · [Español](https://fdittgen-png.github.io/deskilo/guide/setup-es.html) · [Italiano](https://fdittgen-png.github.io/deskilo/guide/setup-it.html)

| Audience | Guides |
| --- | --- |
| Business owners | [Product specification](docs/SPECIFICATION.md) · [Capabilities and evidence](docs/product/CAPABILITIES.md) |
| Operators | [Operations and recovery](docs/guides/OPERATIONS.md) · [Releasing](docs/guides/RELEASING.md) · [F-Droid](docs/guides/fdroid.md) |
| Developers | [Implementation](docs/wiki/Implementation.md) · [Technical reference](docs/wiki/Technical-Reference.md) |
| Architects | [Architecture](docs/wiki/Architecture.md) · [Decision records](docs/decisions/) |

[Browse the project wiki](https://github.com/fdittgen-png/deskilo/wiki)

## Development

A working deployment needs the **full Supabase backend**: PostgreSQL and migrations, Auth, Storage, Realtime and the required Edge Functions. Authentication redirects, service credentials and backups also need configuration.

1. Read [How to run your own server](https://fdittgen-png.github.io/deskilo/guide/en.html#user.backend.how) in the user guide for the in-app wizard and how to point the app at your instance, and the [setup guide](https://fdittgen-png.github.io/deskilo/guide/setup-en.html) for what to decide first. The reference deployment uses hosted Supabase; operating the Supabase platform itself is a separate infrastructure task.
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

The test inventory (`dart run tool/test_inventory.dart`, published with every CI run), [domain invariants](docs/domain/INVARIANTS.md) and [architecture decisions](docs/decisions/) make that work inspectable. Check the latest CI run for actual results on the current commit.

</details>

## Contribute

**Share a workspace template.** Help others find the right setup by describing who your template is for and which workflows it supports.

Test a workflow, translate a guide or [report an issue](https://github.com/fdittgen-png/deskilo/issues). Include the platform, app version, steps and expected result, with personal data removed.

Before opening a pull request, read the [contribution guide](CONTRIBUTING.md) and [project rules](docs/AGENT_RULES.md).

[Roadmap](https://github.com/fdittgen-png/deskilo/issues?q=is%3Aissue+is%3Aopen+label%3Aepic) · [Quality checks](https://github.com/fdittgen-png/deskilo/actions/workflows/quality.yml) · [Release history](https://github.com/fdittgen-png/deskilo/releases) · [Sibling project · Sparkilo](https://github.com/fdittgen-png/tankstellen)

## License

Project-owned documentation is licensed under the same terms as the app; see [Documentation license](DOCUMENTATION-LICENSE.md) for scope and third-party notices.

[AGPL-3.0-or-later](LICENSE) © 2026 Florian DITTGEN. **Anyone who uses, modifies or redistributes the code must credit the author** — keep the copyright notices and show *"Based on DesKilo by Florian DITTGEN"* in the app's legal notices ([additional term, AGPL §7(b)](LICENSE-EXCEPTIONS.md#5-credit-the-author-additional-term-agpl-7b)). It comes with an [app-store exception](LICENSE-EXCEPTIONS.md), a [commercial licence](COMMERCIAL-LICENCE.md) for companies that would rather not publish their changes, and a [trademark policy](TRADEMARK.md) for the name. Free for associations, collectives and individuals; a for-profit company that modifies it either publishes its changes or buys a commercial licence.
