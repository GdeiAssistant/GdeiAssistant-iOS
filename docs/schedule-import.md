# On-device schedule import and local mode

Students of schools that the backend does not cover can import a timetable from their own school site and use it without an account. The client loads a public school catalogue, runs one catalogue adapter in a dedicated web view and keeps the result on the device. No app backend is involved. The school site may require its own sign-in.

## Verification status

Read this before enabling or shipping the feature.

- CI opens the login entry and the school search on a simulator. The school page, import, review and local-mode screens have not been run on a simulator, and nothing has been run on a device.
- No adapter has been exercised against a real school site.
- Compilation and unit tests (`GdeiAssistant-iOSTests/ScheduleImport/`) are verified only by the macOS jobs in `.github/workflows/ios-ci.yml`.

## Trust model

- The scripts come from the community-maintained `ShiGuangSchedule/shiguang_warehouse` catalogue (MIT, see [`THIRD_PARTY_NOTICES.md`](../THIRD_PARTY_NOTICES.md)). The app does not review them at run time.
- The app uses only the catalogue revision recorded in the bundled pin and checks every file against it. A matching digest proves which bytes were fetched, not that they are harmless.
- An adapter runs on the school page with the page's privileges. It can read the page and the user's input and send requests as the page. Other scripts in the same document can also call the bridge.
- The app does not upload the timetable and does not store site passwords, cookies or page contents.

## Catalogue and pin

`GdeiAssistant-iOS/Resources/pin.json` has exactly four fields. They are the repository name, the MIT licence, a 40-character revision and a map from file path to size and SHA-256 digest. Only the index file and `resources/<folder>/adapters.yaml` or `<name>.js` paths are accepted, each at most 4 MiB.

To update the pin, review the catalogue scripts, their network destinations and data handling, and the [licence notice](../THIRD_PARTY_NOTICES.md). Then replace `pin.json` as a whole. The client never falls back to another revision.

Search loads only the school index. Opening a school reads its `adapters.yaml` and the distinct scripts it lists. The parser accepts a strict subset of YAML and rejects anything else.

The catalogue hides an adapter and records the reason when it:

- is one of the two upstream test tools (`GENERAL_TOOL_01`, `GENERAL_TOOL_02` in `GLOBAL_TOOLS`);
- has an empty, malformed or credential-bearing URL, an IP literal host, or the bare `edu.cn` suffix;
- uses a scheme other than `https` or `http`;
- uses `http` for a host outside `edu.cn`.

## Fetching and mirrors

Each file is requested from two mirrors in order, at the pinned revision: a jsDelivr-style CDN and the GitHub raw-content host. Their base URLs are the `ScheduleImportCDN` and `ScheduleImportRaw` keys in `Configs/app-info.plist` and must be HTTPS. The providers can see which paths are requested.

The download session is ephemeral, with cookies, credential storage and URL caching disabled. It refuses redirects, accepts only status 200 for the exact URL, and enforces 12 s per request and 25 s per resource. The body must match the pinned size and digest before it is published atomically.

Files are cached under `ScheduleWarehouse/<revision>/` in Application Support, excluded from backup. Every cache read repeats the size and digest checks. A path that is not in the pin fails before any file or network access.

## Browser and HTTP policy

`ImportWebView` loads the adapter's entry page in a web view with a new nonpersistent data store for each attempt. Navigation to non-web schemes is cancelled. HTTPS pages on any host may load, so external login pages work.

Bridge access is narrower. The page must have the entry URL's scheme and effective port, and its host must be the school domain or, for `edu.cn` schools, a subdomain of it. The school domain is the label before `edu.cn` plus the suffix. For other domains the host must match exactly.

Plain HTTP is allowed only for `edu.cn` hosts, in two layers:

- App Transport Security: `Configs/app-info.plist` sets one exception that allows insecure HTTP for `edu.cn` and its subdomains. `Debug.xcconfig` and `Release.xcconfig` point `INFOPLIST_FILE` at it and Xcode merges it into the generated Info.plist. `NSAllowsArbitraryLoads` stays off. The exception applies to the whole app, not only the import view.
- Web view content rules: all `http://` requests are blocked, except the adapter's own school domain and port when its entry page is HTTP.

An HTTP entry page exposes login details and timetable data to interception, and an intermediary could alter the page that gets bridge access. Callers must check `ScheduleAdapter.isUnencrypted` and warn before `start`. The adapter list, the page and the review screen all mark HTTP.

## Running an adapter

After the user reaches the timetable page, the app calls `runAdapter()` explicitly. The bridge shim and the adapter are injected into the main frame only. Each run has a random tag, and the message handler checks the active view, the security origin and the tag.

Any navigation revokes the handler and cancels pending replies. `detachPage()` must be called when the view goes away. All code is on the main actor (`ScheduleImportViewModel`).

## Bridge validation

The bridge accepts the upstream method names (`showToast`, `showAlert`, `showPrompt`, `showSingleSelection`, `saveImportedCourses`, `savePresetTimeSlots`, `saveCourseConfig`, `saveComboSchedule`, `notifyTaskCompletion`). It parses strict JSON and rejects duplicate keys.

| Limit | Value |
| --- | --- |
| JSON size | 524,288 UTF-16 units |
| JSON nodes / nesting | 65,536 / 16 levels |
| Courses per submission | 2,048 |
| Weeks per course | 128 |
| Time slots / combo templates | 64 / 32 |
| Text field / selection items | 4,096 units / 256 |

A valid submission replaces its section of the in-memory session. An invalid one leaves the previous section intact. Slots cannot change after a combo schedule exists. Only one dialog can be pending. `notifyTaskCompletion` ends the session. Afterwards every call fails.

## Local data

The user saves explicitly from the review screen. The app writes one file, `LocalSchedule/timetable.json` in Application Support, with complete file protection and backup exclusion. It holds the completed session, school and adapter identifiers, school name, catalogue revision, import time and the HTTP flag.

On read the store checks the version, the canonical encoding, a SHA-256 checksum and the session fields. An unreadable file counts as absent. A failed save leaves the previous file intact.

Signing in, leaving local mode and discarding a review keep the file. Only the delete action in local mode removes it.

`LocalTimetable.forWeek(_:)` maps exact week membership onto the app's one-based timetable model and keeps three groups outside the grid logic: courses with custom times, courses beyond section 64, and weeks above 128. It does not guess a section or choose a combo template.

## Screens and local mode

The root route is decided in `AppRootView`, `AppContainer` (`App/AppRouter.swift`) and `ImportPresentation.rootRoute`:

1. An account session shows the main tabs. `LocalModeRepository.hasAccount` follows `SessionState.isLoggedIn`.
2. Otherwise a saved timetable with local mode enabled shows the local home.
3. Otherwise the login screen shows.

At launch the saved timetable is restored before the account session. Signing out leaves local mode and lands on the login screen.

The login screen has a secondary row for students of other schools. It enters local mode when a timetable exists and starts an import otherwise. `ScheduleImportFlowView` is presented full screen above both roots.

The flow covers search, school and methods, page and review. It explains the catalogue before sign-in, warns before HTTP pages and answers every bridge request once. On the page, back walks the site history first and then cancels the attempt.

The local home shows the saved timetable with no account or community features:

- a week and day view, using the timetable grid when the sections fit `ImportPresentation.gridSections` and a list otherwise;
- separate lists for custom-time courses and courses outside the grid;
- the source school, import date and an HTTP note;
- a menu to import again, to sign in with a school account, and to delete the timetable after confirmation.

The current week is derived only when the school supplied a semester start date. Pure presentation rules live in `ImportPresentation` and are unit tested.
