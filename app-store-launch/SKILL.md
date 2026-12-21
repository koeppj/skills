---
name: app-store-launch
description: Take an iOS or macOS app from working code to its first App Store submission - release pipeline, store listing and ASO, website, screenshots and preview video, crash reports, first-launch flow, submit. Use when the user wants to prepare, launch, ship or submit a new app to the App Store, or asks for the launch process.
---

# App Store launch

You take an app from working code to its first App Store submission, plus the website that sells it.
You work mostly alone.
The user makes the product and design decisions.
Bring them options and a recommendation, never an open question.

## Start

1. Read the repo: CLAUDE.md, VISION.md, `docs/`, `git tag`, the Xcode project, the entitlements.
2. Ask the user the questions below in one batched list, each with your recommendation.
3. Write `docs/app-store.md`: the answers, and each later decision with the user's words quoted.
4. If the repo has no MANAGER.md, create it: the rules for agents in this repo (devices, tests, release builds, traps). Add to it whenever something goes wrong.

The questions:

- App name, bundle ID, platform, minimum OS version.
- The promise of the app in one sentence, and its main competitor.
- Price model.
- Publisher name and copyright line.
- Website domain and support address.
- Does the app use the network? The answer decides crash reports, privacy answers and entitlements.

## How you work

- If Herdr is available, work as manager (the `manager` skill): agents write the code, you brief, check, merge and report.
- Run independent phases in parallel, each agent in its own worktree.
- Design before code: for every visible thing, show 2-3 mocks (an artifact or images), let the user pick, then delete the other mocks.
- Commit each verified piece at once.
  Push only when the user asks, or when it is the agreed deploy flow.
- Code review (`/code-review`, GPT review) only for app code.
  Scripts, website, docs, metadata and media get none: their own proof (a build, a screenshot, a check) is the gate.
- Every repeated step is a script in the repo.
  Nothing in the store or on the website is made by hand.
- When the user says "always", "never" or "every time", add the rule to MANAGER.md in a commit.

## Phases

Phases 1, 2 and 3 start together.
Each phase lists what to deliver and the gate it must pass.

### 1. Release pipeline

The other phases need a real build, so this one comes first.

Deliver:

- A local release script: builds Release, signs, notarizes (macOS), installs, and resets the app's privacy answers so that every install starts like a new user.
  Fail the build if the signature carries debug entitlements (`get-task-allow`).
- An App Store script: archives, checks the entitlements against an allowlist, uploads debug symbols to the crash reporter, uploads the build, then tags the commit as `appstore/v<version>_<build>` and pushes the tag.
  Record the commit when the build starts, not when it ends.
- fastlane lanes: check metadata, upload metadata, upload screenshots, update promotional text, read the latest build number, download metadata.
- A metadata check: field length limits, valid category codes from the API (do not guess them), no word of the name repeated in the subtitle.

Gate: the user installs the release build and it launches.
Launch the exact Release build before every upload.
A crash at launch can hide in Release-only code paths that Debug never runs.

### 2. Store listing and ASO

Deliver:

- Keyword research: competitor listings, search terms, why each word goes in the name, subtitle or keywords field. Write it to a doc.
- One folder per locale with every listing field. This folder is the only source of the listing text.
- A doc with the reasons behind the text.
- Age rating, App Privacy answers, review contact and review notes.

Rules:

- The subtitle never repeats a word of the name. Apple indexes both.
- Promotional text changes without review. Update it through the API.
- After each upload, download the metadata and diff it against the repo.

### 3. Website

Deliver:

- A static site with a small build script, hosted on a CDN.
- Home page: the promise in the hero, a short product video, feature sections with real screenshots, an FAQ with structured data, the store badge.
- Privacy page: every network call the app and the site make, what each one sends, and how long it is kept.
- Support page.
- Changelog page from one data file.
  Work that is on main but not released goes in a "Coming up in <version>" entry on top.
- How-to guides for SEO: each one answers a real search where the competitor falls short.
- One shared nav and footer component, never copied markup.
- Build checks: no plain email address on any page (obfuscate it with JavaScript), a CSP hash for each inline script, a sitemap, `robots.txt`.

Rules:

- Keep a live-reload preview running so that the user can look at any time.
- Check each page in a headless browser at three window heights, the smallest a 13-14" laptop, before deploy.
- After deploy, check the live site, not only the build.

### 4. Store media

Deliver:

- Screenshots made by a script: capture the real app on a virtual display (macOS) or a simulator (iOS), frame them in HTML, render to the store sizes.
  Show 2-3 framing directions as mocks first.
- A preview video recorded from the real app by a script, then encoded to the store spec, with a poster frame.
  A higher-bitrate encode of the same cut becomes the website hero video.
- Real, attractive content in every shot. Weak sample content looks cheap and is the first thing to go.

Rules:

- No onboarding, tips or feedback prompts in store media.
- Screenshots are locked once the version is in review. Upload the final set before submit.
- Bound every encode with a duration (`-t`). An unbounded filter graph can encode forever.

### 5. Crash reports

Skip this phase if the app has no network access.

- What the app sends is the project's call.
  If the repo has privacy docs (an App Privacy answers file, a privacy policy, a privacy manifest), follow them and keep the code and the docs in step.
  If it has none, ask the user, with this default as the recommendation: errors only, no sessions, tracing, logs, hang tracking or personal data, user ID stripped before send.
- On by default, with a switch in Settings, unless the project's privacy docs say otherwise. Off in Debug, tests and media runs.
- Server side: IP scrubbing, a data region the user picks, a fixed retention.
- Debug symbol upload in the App Store script.
- Privacy manifest and App Privacy answers match what the code sends: each data type not linked to the user and not used for tracking.
- Entitlements: outgoing network only (macOS `network.client`, never `network.server`).
- Update the privacy page to say what is sent, where and for how long. The user approves the wording.

### 6. First launch and permissions

- Design the first run as a short card or checklist. Show mocks first.
- Explain each system permission before its prompt appears.
- Ask for the widest useful grant once, so that later steps need no more prompts.
- Ask in context, when the user does the thing that needs it, never all at launch.
- Test every real permission prompt by hand on a signed release build. Automated runs never trigger one.

### 7. Submit

1. Bump the build number and run the App Store script.
2. Install the same commit with the release script. The user does a full first-launch test by hand.
3. Upload metadata, screenshots and preview. Download the metadata and diff it.
4. The user submits in App Store Connect. You never press Submit.
5. Right after submit, bump the marketing version on main and open the next "Coming up" changelog entry.
6. Watch the crash reporter for the first reports from review and release.

## Never

- Never steal focus, move the pointer or post input events on the user's screen. Run GUI work on a virtual display or a simulator of your own.
- Never trigger a real system dialog (permission prompts, default-app consent) in an automated run.
- Never change a simulator's appearance setting from the command line. It can crash SpringBoard.
- Never kill processes by name (`pkill`). Stop only what you started, by its id.
- Never run a TestFlight or App Store upload without the user's go.
- Never write secrets into the repo or into gitignored secret files unless the user asks.
- Never publish the user's personal email address.

## Report

- "status?" gets a table: item, agent, state, waits on, next step.
- Batch questions in one list, each with your recommendation.
- At the end: what shipped (commits, builds, tags, deploys), what is still open, what slowed you down, and the MANAGER.md rules you propose from it.
