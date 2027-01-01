# Security

## Report a weakness

Write to us in private: on the [Security page of this repository](https://github.com/fdittgen-png/deskilo/security), choose **Report a vulnerability**. Only you and the maintainer can read the report. You need a GitHub account.

If the button is not there, open an [issue](https://github.com/fdittgen-png/deskilo/issues/new) that says only "I would like to report a weakness". You get a private place to write. Please put no details in a public issue, a pull request or a discussion.

What helps us:

- where it is: the app (which system and version), the web app, a server function, the database, or the firmware of the till's board;
- what somebody can do with it, and what they need for it: an account, a role, the same network, the device in their hands;
- the steps to see it, on an installation of your own or in the Demo;
- whether anybody else knows about it, and whether you want to be named.

## What happens then

You get an answer within a week: whether we see the same, and what we do next. We tell you when the correction is out, and agree with you on the day the details become public. DesKilo is made by one person, and there is no reward to pay.

## Which versions are corrected

The newest release of each channel: Google Play, TestFlight, the F-Droid build, the installers for Windows and macOS, the web app, and the firmware of the till's board. A correction comes with the next release, never for an older one. Who runs a server of their own gets it by updating the server and the app.

## Please do not test on installations of others

The people in a DesKilo installation are the members and customers of a real business. Test in the [Demo](https://fdittgen-png.github.io/deskilo/), which stays on your device, or on a server you set up yourself. Do not try accounts, badges, addresses or load on somebody else's.

## Known weaknesses of parts

DesKilo ships libraries of others. The lock files of the app, of the server functions and of the firmware name them with their versions. Each release train makes one list of them, in the form of CycloneDX, and keeps it for 90 days with its run. A build that is published alone, such as the F-Droid build, has none.

The list does not hold everything that runs:

- What the builds for Android, iOS and macOS add on their own side of a package has no lock file.
- The libraries that the server functions name are delivered in exactly that version. What those libraries bring along is listed in the version that was tested; the server can take a newer one on the day of the delivery.

Every morning, [Status · Known weaknesses of parts](.github/workflows/known-weaknesses.yml) asks the public database [osv.dev](https://osv.dev) about the packages from pub.dev and npm in the list. When there is something new, it opens one issue that says "an entry to read" and names the run. The run's page shows the entries. A person reads them and does one of two things:

- **It concerns us:** update the part. If it can be used against DesKilo before the update is out, write the details into a private advisory, not into the issue.
- **It does not:** add the entry to [`docs/security/parts_set_aside.json`](docs/security/parts_set_aside.json), with the reason, today's date and a day within a year to look again. On that day it is told once more.

Then close the issue. The check stops no release, and it does not know everything: the run's page also names what it cannot be asked about, such as the parts of the firmware and Flutter itself. Red means "not asked", never "nothing found".

A list of parts is no proof of security, and we claim none.

The threat model is in [`docs/security/THREAT_MODEL.md`](docs/security/THREAT_MODEL.md).
