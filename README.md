<img align="right" src="assets/close-illustration.svg" alt="SmartClose: closing a macOS window" width="260">

# SmartClose

Ultimate MacOS App Closing Solution.

<!-- Drop a short screen recording named example.gif in the repo root; it will render here automatically. -->
<!--
![SmartClose in action](example.gif)
-->

[![All Contributors](https://img.shields.io/badge/all_contributors-4-orange.svg?style=flat-square)](#contributors)

<br clear="all">

---

I created SmartClose because, recently, There are many new macos users arround and My self also switching between Windows and macOs too often, and I find it really annoying that when I click the red close button on the last window of an app, the app doesn't quit. So I made SmartClose to fix this issue.

**Basic idea: If you click the red close button on the last normal window of an app, SmartClose politely quits the app. If there are multiple windows, it just closes the one you clicked. If anything is ambiguous, it does nothing.**

SmartClose is a macOS menu bar utility that makes the red close button behave more like Windows. When you close the last normal window of an app, SmartClose politely quits the app. If there are multiple windows, it only closes the one you clicked.

SmartClose is conservative by design. If anything is ambiguous, inaccessible, or potentially unsafe, it passes the close through instead of forcing behavior.

<img src="assets/close-gesture.svg" alt="The macOS window controls with the red close button highlighted" width="148">

*The red button closes a window as usual. On the last normal window, SmartClose requests a normal quit.*

## Why it exists

On macOS, clicking the red close button usually closes a window but keeps the app running. That is native behavior, but it feels inconsistent if you switch between Windows and macOS frequently or expect single-window apps to quit when their last window closes.

## What SmartClose changes

- If the app has more than one normal window, SmartClose leaves the close behavior alone.
- If the app has exactly one normal window, SmartClose requests a normal quit.
- If anything is ambiguous or inaccessible, SmartClose does nothing.

## Homebrew

<img src="assets/homebrew.svg" alt="Homebrew" width="32"> SmartClose is not on Homebrew yet. Use the [official DMG](https://github.com/mahirozdin/SmartClose/releases) for now.

To list an app in its official cask repository, Homebrew asks for [at least 225 stars, 90 forks, or 90 watchers](https://docs.brew.sh/Package-Acceptance-Policy#notability) when the developer submits it.

⭐ **Want `brew install --cask smartclose`?** If you find SmartClose useful, [star this repository](https://github.com/mahirozdin/SmartClose) to help it get there.

## Safety model

- SmartClose only acts when it can reliably inspect windows through Accessibility APIs.
- If required permissions are missing, SmartClose stays disabled.
- It does not use pixel color detection or coordinate heuristics.
- It never force-quits apps.

## Requirements

- macOS 13.0 or later
- Accessibility permission
- Input Monitoring permission

SmartClose is available in English and Russian and follows your macOS language preference.

## Install

### Download a release

1. Download the latest `SmartClose-<version>.dmg` from [GitHub Releases](https://github.com/mahirozdin/SmartClose/releases).
2. Open the disk image and drag `SmartClose.app` into `Applications`.
3. Launch SmartClose from `Applications`.
4. Complete onboarding and grant the requested permissions.

Each release also includes a notarized ZIP of the same app bundle and a SHA-256 checksum file.

### Build from source

1. Open [SmartClose.xcodeproj](./SmartClose.xcodeproj) in Xcode.
2. Select the `SmartClose` scheme.
3. Build and run.

## Menu bar status

Open the SmartClose menu and point to Status to change its mode.

<img src="assets/status-menu.svg" alt="SmartClose status menu in English" width="740">

*Menu bar status and switching controls.*

- Enabled — SmartClose is active.
- Disabled — choose Disable SmartClose to stop it; choose Enable SmartClose to turn it back on.
- Paused — choose Pause for 1 hour to suspend SmartClose temporarily, or Resume SmartClose to return early.

## Configuration

- Ignore list and allow list with `*` wildcard support
- Per-app policies: default, always normal close, always quit on last window, quit when last document closes, disabled
- Hidden and minimized window handling toggles
- Optional Cmd+W handling (experimental, off by default) — see below
- Pause mode
- Launch at login

After setup, **Launch at login** starts SmartClose without opening Settings, whether the menu bar icon is shown or hidden. To open Settings, launch SmartClose from Applications, Spotlight, or Finder; this also works when it is already running with its icon hidden.

The initial setup still opens until it is completed. Necessary macOS permission prompts and Sparkle update dialogs retain their normal behavior.

### Inspect a saved bundle ID or pattern

Open Settings → App Rules and select Ignore List, Allow List, or Per-App Rules.

<img src="assets/app-rules.svg" alt="SmartClose App Rules in English with the Ignore List and a Bundle ID popover" width="850">

Click the information button next to Safari to view its saved ID (`com.apple.Safari`). **Copy ID** copies the saved identifier or wildcard pattern without changing the rule.

### Find an app and set a rule

Open **Settings → Find App ID**. Enter a name and press Return, or leave the
field empty and click **Choose App…** to select an application. SmartClose reads
the bundle ID locally without launching the app. If names match, check the path.

<img src="assets/find-app-id.png" alt="Find App ID screen showing Notes, Copy ID and Add to" width="850">

*Find Notes (`com.apple.Notes`). Use Copy ID to copy its identifier without changing your rules, or Add to… to add it to the Ignore List or Allow List.*

- **Copy ID** copies the exact identifier without changing your rules.
- **Add to…** adds it once to the selected list. Adding an app to **Allow List**
  leaves the **Use allow list** switch unchanged. If an app is in both lists,
  **Ignore List** takes priority.
- To enter a case-sensitive pattern such as `com.example.*`, use **App Rules**
  and type it manually. Automatic lookup only accepts exact IDs.
- Under **Per-App Rules**, click the sliders next to an existing app to change
  its policy. The information button shows the saved ID or pattern.

### Add a bundle ID manually

<img src="assets/add-bundle-id.svg" alt="App Rules: Allow List, Ignore List, Per-App Rules and a Bundle ID input with Add" width="850">

Open **App Rules**, choose the appropriate tab, paste the copied Bundle ID and click **Add**. For Per-App Rules, select a policy before adding.

### Diagnostics

Choose **Show Diagnostics** in the menu bar or open **Settings → General →
Show Diagnostics** when the menu bar icon is hidden. Expand **Diagnostics
Settings** in that window to enable diagnostics or change the logging level.

### Cmd+W handling (experimental)

By default SmartClose only reacts to the red close button. You can optionally
enable the same smart-close behavior for the `Cmd+W` shortcut from **Settings →
Behavior → Handle Cmd+W (experimental)**.

It is intentionally conservative and **off by default**, because `Cmd+W` also
closes tabs, documents, and editor panes in many apps. When enabled, SmartClose
never intercepts the keystroke: it lets the app handle `Cmd+W` normally first,
then re-checks the window count over a short bounded retry window and requests a
normal quit only if that actually closed the app's last normal window. It honors
the ignore/allow lists and per-app rules, and never acts on SmartClose itself.

### Quit when last document closes (per-app rule)

Some apps keep an empty window open after their last document closes. Adobe
Illustrator's empty Application Frame, for example, is still reported to
Accessibility as a standard window, so the window count never reaches "last
window". For apps like this, add a per-app rule (**Settings → App Rules → Per-App Rules**)
with the policy **Quit when last document closes**:

- The red close button or `Cmd+W` always goes through normally, so the app
  closes the document itself and shows any save prompt.
- SmartClose then asks the app for its document count over Apple Events (the
  same as `tell application id "…" to count documents`) for about 3 seconds,
  and requests a normal quit only when the app reports zero open documents and
  at most one standard window (the empty frame) is left. If you answer a save
  prompt after that, the app stays open.
- Closing a panel or dialog (or pressing `Cmd+W` in one) never quits.
- If the count cannot be read (no permission, no reply, or the app does not
  support AppleScript documents), SmartClose does nothing.
- `Cmd+W` still requires **Handle Cmd+W (experimental)** to be on.

macOS asks once for permission to let SmartClose control that app
(**Privacy & Security → Automation**). Use this rule only for apps that support
AppleScript documents, such as Adobe Illustrator, InDesign, and Photoshop, and
add it with the app's exact bundle ID rather than a wildcard.

## Permissions

SmartClose uses macOS Accessibility APIs to detect the close action and inspect windows, plus Input Monitoring to receive the global close-button click.

Apps you set to **Quit when last document closes** also need Automation permission, which macOS requests once per app.

Detailed permission notes live in [docs/permissions.md](./docs/permissions.md).

## Releasing

Release and notarization steps live in [docs/release.md](./docs/release.md).

The repository includes:

- [scripts/release_local.sh](./scripts/release_local.sh) for local signed and notarized builds
- [scripts/create_dmg.sh](./scripts/create_dmg.sh) for DMG packaging
- [release.yml](./.github/workflows/release.yml) for GitHub Actions releases

## Known limitations

- Accessibility and Input Monitoring are both required.
- Some apps expose windows in non-standard ways.
- Electron or custom windowing toolkits may behave differently.
- Behavior can vary across third-party macOS apps with unusual window lifecycles.
- The Mac App Store is not a good fit for this permission model.

## Documentation

- [FAQ](./docs/faq.md)
- [Contributing](./CONTRIBUTING.md)
- [Changelog](./CHANGELOG.md)

## Contributors

Thanks goes to these wonderful people ([emoji key](https://allcontributors.org/docs/en/emoji-key)):

<!-- ALL-CONTRIBUTORS-LIST:START - Do not remove or modify this section -->
<!-- prettier-ignore-start -->
<!-- markdownlint-disable -->
<table>
  <tbody>
    <tr>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/mahirozdin"><img src="https://avatars.githubusercontent.com/u/9491185?v=4?s=100" width="100px;" alt="Mahir Taha Özdin"/><br /><sub><b>Mahir Taha Özdin</b></sub></a><br /><a href="https://github.com/mahirozdin/SmartClose/commits?author=mahirozdin" title="Code">💻</a> <a href="https://github.com/mahirozdin/SmartClose/commits?author=mahirozdin" title="Documentation">📖</a> <a href="#maintenance-mahirozdin" title="Maintenance">🚧</a> <a href="#design-mahirozdin" title="Design">🎨</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/sohate"><img src="https://avatars.githubusercontent.com/u/81889148?v=4?s=100" width="100px;" alt="sohate"/><br /><sub><b>sohate</b></sub></a><br /><a href="#ideas-sohate" title="Ideas, Planning, & Feedback">🤔</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/cseelye"><img src="https://avatars.githubusercontent.com/u/15304724?v=4&amp;s=100" width="100px;" alt="Carl Seelye"/><br /><sub><b>Carl Seelye</b></sub></a><br /><a href="https://github.com/mahirozdin/SmartClose/commits?author=cseelye" title="Code">💻</a> <a href="https://github.com/mahirozdin/SmartClose/commits?author=cseelye" title="Documentation">📖</a> <a href="#bug-cseelye" title="Bug reports">🐛</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/Snowman833"><img src="https://avatars.githubusercontent.com/u/272032729?v=4?s=100" width="100px;" alt="Snowman833"/><br /><sub><b>Snowman833</b></sub></a><br /><a href="https://github.com/mahirozdin/SmartClose/commits?author=Snowman833" title="Code">💻</a> <a href="#design-Snowman833" title="Design">🎨</a> <a href="#bug-Snowman833" title="Bug reports">🐛</a> <a href="https://github.com/mahirozdin/SmartClose/commits?author=Snowman833" title="Tests">⚠️</a> <a href="https://github.com/mahirozdin/SmartClose/commits?author=Snowman833" title="Documentation">📖</a></td>
    </tr>
  </tbody>
</table>

<!-- markdownlint-restore -->
<!-- prettier-ignore-end -->

<!-- ALL-CONTRIBUTORS-LIST:END -->

This project follows the [all-contributors](https://github.com/all-contributors/all-contributors) specification. Contributions of any kind — code, ideas, docs, bug reports — are welcome!

## Privacy

All logic runs locally on your Mac. SmartClose does not send telemetry by default.
