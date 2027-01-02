<div align="center">

**One account for the person, one set of books for each business: how the Me space and connected organisations fit together.**

[Home](Home) &nbsp;·&nbsp; [Architecture](Architecture) &nbsp;·&nbsp; **Me space and organisations** &nbsp;·&nbsp; [Implementation](Implementation) &nbsp;·&nbsp; [Technical reference](Technical-Reference) &nbsp;·&nbsp; [User guide](https://fdittgen-png.github.io/deskilo/guide/en.html)

</div>

> **Businesses stay separate. People are connected.** A workspace is one business: one country's rules, one currency, one clock, its own members, rights and records. **Me** is the person's own account. It gathers what each business lets that person see and never merges two businesses' records, rights or amounts.

This page describes the model once the open work in the queue is delivered. Each section ends with its status: **in the app** (merged and in the Demo), **in progress** (an open issue is building it) or **planned** (defined, not yet started).

## The picture, from the Demo

<picture><source media="(prefers-color-scheme: dark)" srcset="images/diagram-me-network-dark.svg"><img src="images/diagram-me-network-light.svg" alt="The Me space and connected businesses, drawn from the Demo. Ada Lindqvist's Me lists every business she belongs to: the organisation Atelier du Marché, headed by Pézenas (France, euros) with houses in Leipzig, London, New York, Zurich and Milan, each in its own currency, and Kraków added as a house abroad; and, outside the organisation, the Berlin practice and Studio Brighton, which she also owns. Bruno Kessler's Me lists the houses he is a member of and the two businesses he owns, Kessler Conseil and the Épicerie du Marché. Party links join businesses: the Atelier's supplier record for mats is linked to Kessler Conseil, and the Berlin practice's teacher Bruno Kessler is linked to Kessler Conseil with his hours shared. The public directory lists other places, such as Le Quai Numérique in Sète and La Fabrique des Halles in Béziers, which either person can find in Discover." width="100%"></picture>

The Demo has the same shape as a real installation. Every name in the picture is a business or a person in the Demo:

| In the Demo | What it shows |
|---|---|
| **Atelier du Marché**, Pézenas (France, EUR) | The head of an organisation, and the business a visitor lands in. |
| **Leipzig** (EUR), **London** (GBP), **New York** (USD), **Zurich** (CHF), **Milan** (EUR) | Houses of the organisation. Each is a business of its own, in its own country and currency. |
| **Kraków** (PLN) | The house abroad a visitor adds in one guided task. It stays dormant until it is added. |
| **Berlin practice** (EUR), **Studio Brighton** (GBP) | Businesses Ada owns outside the organisation: a practice without places, and a studio that gives yoga and Pilates, and French with a tutor. |
| **Kessler Conseil** (freelancer), **Épicerie du Marché** (shop) | Businesses Bruno owns. Bruno is also a member of the Atelier's houses. |
| **Le Quai Numérique**, **La Fabrique des Halles** | Other places in the public directory, found through **Discover**. |
| The **development twin** of Pézenas | A test copy of a business. What is tried there reaches production only through a deployment. |

## Three ways businesses connect

### 1. An organisation of houses

A business works in one country and one currency. A customer with a site abroad therefore does not get a second currency inside the business: it gets an **organisation**. The organisation has one **head**, and each site in another country or currency is a **house**, a business of its own.

- **Adding a house abroad** is one task: **Add a house abroad**. The roles, the booking and validation rules, the reminders and the features available in that country travel with it. The plans, services and packages arrive inactive, to be priced.
- **Figures sit side by side, never added together.** The organisation's **Overview** shows each house in its own currency, with **Totals per currency**. A house whose finances you may not read is named without its figures.
- **Members move between houses on request.** A member of one house can ask to join another. Each house decides, or switches on *Members of the other houses are welcome here* so that the request is accepted at once. Bookings and invoices stay with the house where they were made.
- **Only owners change the shape.** Only an owner of both the business and the head can add a house or take one out. The head leaves last.

*Status: in the app.*

### 2. Party links between independent businesses

Two businesses that work together stay separate, and a **party link** joins one record in each. The business that keeps the record asks for the link, the other business's owner sees the request in their inbox and confirms it, and either side can end the link.

- **A supplier link.** The Atelier's supplier record for mats is linked to Kessler Conseil, the business Bruno runs. A purchase from that supplier is a sale in Bruno's books.
- **A teacher link.** The Berlin practice's teacher Bruno Kessler is linked to Kessler Conseil, and the practice shares the classes he held. Kessler Conseil reads those hours next to its customer and invoices from its own books. Nobody else writes an invoice on Bruno's behalf.

The person who manages services asks for a teacher link, and the person who manages purchases asks for a supplier link. A link shares only what its kind names.

The same person can have several roles at once: Bruno is a member at the Atelier, a supplier to it, a teacher at the practice and the owner of two businesses. Each role appears only where the business has switched on the matching features. A room used for classes can also be an office booked for coworking or rented out, and a class blocks the bookings and rentals that would overlap it.

*Status: supplier and teacher links in the app. More shared rooms and rentals are being delivered under the roles-and-spaces work.*

### 3. The public directory

A business can list a public page with its presentation, opening hours, conditions and hosts. Anyone signed in finds the page in **Discover** and can ask to join or write to the hosts, when that business takes enquiries. A business that takes no enquiries offers only to join, with its e-mail to copy.

*Status: in the app.*

## The view from the Me space

**Me** belongs to the person, not to a business. It is the first screen after sign-in, and it reads each business with the rights the person has *in that business*: an owner sees owner figures and a member sees their own bookings and bills.

| Me shows | Across which businesses |
|---|---|
| **My places**, grouped and sorted by the person, with **Open** and **Leave this place** | Every business the person belongs to, on this server or on another installation (**Connected installations**). A place on another server opens on that server's own connection. |
| **Example businesses**, below the places | Made-up businesses this server shows to everybody, to look at and not to change. [My places and the example businesses](My-Places-and-Examples) explains both. |
| **Next up** and **Needs you**: bookings, classes, waiting-list offers, requests, documents to pay | All of them, in one list, with times in the person's zone. |
| **Calendar**: classes, classes you teach, requests, decisions, invoices received and due, reminders | All of them. A filter shows one business. Invoices and reminders from businesses where the person is a customer but not a member are included. |
| **Shared meetings** | People from any business you share, who allow invitations. Someone who does not allow invitations cannot be found. |
| **Calendar export and subscription** | A calendar file, or an address for Outlook, Apple Calendar or Google Calendar. It shows **busy times only** unless the person chooses **Every date in full**. |
| Money | **Per currency, never added.** A person with invoices in euros and pounds sees two totals. |
| **Who sees me** | One audience per part of the profile (name and photo, profession and bio, contact, presence, who may start a conversation): nobody, members of my places, members of chosen places, or anyone signed in. **How others see me** previews the result. |
| **Discover**, **Messages** | The directory and the person's conversations. |

From Ada's Me, the picture above becomes one list of her places (the organisation's houses, the practice and the studio), one calendar and money in EUR, GBP, USD and CHF. From Bruno's Me, it becomes the houses where he is a member and books desks, the classes he teaches at the practice, the bill he owes the Atelier and the two businesses he runs.

**What a business you join can see:** your name and photo once you ask to join. Your WhatsApp number, your status and when you were last seen are shown only as you choose under **Who sees me**. **Businesses that know me**, on the same page, lists every business of the installation that knows you, in what capacity, since when, and which parts of your profile reach it. Leaving a place ends your membership. Your bookings, invoices and messages stay with the business, and erasing your data is a separate step under Privacy.

**Me has no feature switches.** A business switches its own modules on and off, but no business and no installation can switch off a person's Me functions. Each person hides what they do not use (calendar, shared meetings, calendar export, Discover, messages) in their own profile. Hidden functions leave the menu on every device and come back unchanged when shown again.

*Status: in the app. The studio setup with its Me journey (#4794) and the desktop layout of these pages (#4795) are in progress.*

## Across installations

An installation is one of three kinds: **Combined** (accounts and businesses on one server, the usual choice), **Personal home** (accounts only) or **Workspace host** (businesses only). A workspace host names the personal home of its people and checks it before recording it. A person's Me therefore lists places on other servers without moving their account. Each place opens on its own server.

*Status: in the app.* **Planned:** the Me space as a published, versioned open standard that other apps can use with the person's consent (#4748). This is taken last, and its definition is finished before it is implemented.

## Where it is decided

- The organisation of businesses, rather than several currencies inside one business, was decided on #3965.
- Roles that overlap (member, vendor, teacher, freelancer) and shared rooms: #4690.
- The Me calendar, shared meetings and the calendar feed: #4735.
- Me functions are always available and each person hides them individually: #4758.
- The isolation rules behind all of this are in [Architecture](Architecture): row level security per workspace, and every multi-user write through a checked server function.
