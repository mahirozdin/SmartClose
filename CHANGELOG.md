# Changelog

## 0.5.0
- Redesign Settings, Diagnostics, onboarding, and the menu bar menu, with a new app icon. Settings are now grouped into General, Behavior, App Rules, and Find App ID. **Enable/Disable SmartClose** and **Pause for 1 hour** moved into the **Status** submenu, and the diagnostics options moved from Settings to the Diagnostics window (#34).
- Add **Find App ID**: search for an app or choose it, then copy its bundle ID or add it to the ignore or allow list. The app is never launched (#34).
- Add a choice of menu bar icon, including your own images (#34).
- Fix: turning SmartClose off could leave its event monitor registered with macOS, and clicks could stop reaching apps. The monitor is now removed completely (#34).
- Fix: the event monitor kept an extra reference to every click and keystroke it passed through, so memory use grew over time (#34).
- Fix: a pending `Cmd+W` check now honors a pause, a disabled SmartClose, or a rule change made while it was waiting (#34).
- Fix: importing an empty or unrelated JSON file no longer resets all settings. Failed imports and exports now show an error (#34).
- Fix: Select All, Cut, Copy, and Paste shortcuts now work in SmartClose's text fields, including on AZERTY, Dvorak, and Turkish F layouts (#34).

## 0.4.3
- Add a per-app policy, **Quit when last document closes**, for apps that keep an empty window open after their last document closes. Adobe Illustrator keeps its empty Application Frame open as a standard window, so SmartClose never saw the last window close (#29). InDesign's windows could be classified as ambiguous, so SmartClose passed the close through (#30). With this policy the close goes through normally, then SmartClose asks the app for its document count over Apple Events and requests a normal quit only when none remain. It works for the red close button and, when enabled, `Cmd+W`. macOS asks once per app for Automation permission. If the count cannot be read, SmartClose does nothing.
- Diagnostics for the red close button now list why windows were ignored or why the classification was ambiguous.
- Per-app rules are now read leniently: a rule with a policy this version does not know is skipped instead of resetting all settings. Versions before this one cannot read the new policy, so downgrading after using it, or importing such a settings file into an older version, resets SmartClose's settings.

## 0.4.2
- Fix: ignore-list entries and per-app rules for Docker Desktop (`com.docker.docker`) had no effect, so SmartClose still quit Docker Desktop when its window was closed. Docker Desktop's windows belong to a UI app nested inside the faceless `Docker.app` agent (`com.electron.dockerdesktop`). SmartClose now also applies rules written for the faceless host app that embeds the window's app. The app's own per-app rules still take precedence, and regular apps that bundle other apps (for example Xcode and Simulator) are unaffected. Diagnostics name the host when its rule decided the outcome (#25).
- Fix: launch silently at login after setup, including when the menu bar icon is hidden. Explicitly launching or reopening SmartClose opens Settings regardless of icon visibility; incomplete setup continues to show onboarding (#23).

## 0.4.1
- Fix: on macOS 27, clicking anywhere in SmartClose's own Settings window (or its menu bar icon) while monitoring was active could crash SmartClose with `EXC_BREAKPOINT`. The event monitor ran an Accessibility hit-test against SmartClose itself, which made SwiftUI update off the main thread. SmartClose now recognizes its own windows from the WindowServer window list before any Accessibility query and passes those clicks straight through. Behavior on older macOS versions is unchanged (#20).

## 0.4.0
- Fix: rapid multi-window `Cmd+W` sequences can leave a stale pre-close window count in macOS Accessibility, which prevented SmartClose from checking whether Terminal's final window had closed. SmartClose now arms verification for any confident positive pre-close count and still quits only after the post-close count reaches zero (#10).
- Add a complete Russian interface covering onboarding, Settings, menu bar actions, permission and recovery states, diagnostics, app rules, and file panels (#14).

## 0.3.4
- Fix: Safari can expose a minimized standard window as `AXDialog`, which made SmartClose incorrectly treat the remaining visible window as the last window even when minimized windows were configured to count. SmartClose now treats this case as ambiguous and safely passes the close through (#11).
- Fix: hiding the menu bar icon no longer leaves Settings unreachable. Launching SmartClose again opens Settings so the icon can be restored (#11).
- Fix machine-specific README links so documentation and project links work on GitHub and in any local checkout (#11).

## 0.3.3
- Fix: Cmd+W handling could pass through on macOS 26 when the just-closed last window was still reported briefly by the accessibility/window APIs (#8). SmartClose now retries the post-Cmd+W verification for a short bounded window and records the before/after samples in diagnostics.

## 0.3.2
- Fix: closing an app's auxiliary window quit the whole app (#6). Clicking the red close button on a non-standard window — e.g. CotEditor's Find & Replace panel, a dialog, or a floating inspector — was treated as closing the last window and quit the app, even with the main window still open. SmartClose now only quits when the window you close is itself a standard window.

## 0.3.1
- Fix: optional Cmd+W handling never quit any app (#3). When an app's last window closed, the window count came back 0 but flagged "ambiguous", which suppressed the quit. SmartClose now counts windows just before Cmd+W and, when there was exactly one normal window that is then gone, requests the quit reliably.

## 0.3.0
- Add automatic updates via [Sparkle](https://sparkle-project.org). SmartClose now checks for new releases and can download/install them in the background; a "Check for Updates…" menu item and an "Automatically check for updates" setting are included. (Existing 0.2.0 users update to 0.3.0 manually once; updates are automatic from 0.3.0 onward.)

## 0.2.0
- Add optional, experimental Cmd+W handling (off by default). SmartClose lets the app handle Cmd+W normally first, then requests a normal quit only if that closed the app's last normal window. Honors ignore/allow lists and per-app rules. (#1)
- Fix: closing SmartClose's own window no longer quits the app — SmartClose now hard-excludes itself.
- Add an app icon.
- Add a Contributors section to the README (all-contributors).

## 0.1.0
- Initial SmartClose release.
