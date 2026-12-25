# Architecture

## Application lifecycle

`ScratchpadApplication` explicitly constructs `NSApplication` and its delegate. The regular activation policy and `LSUIElement = NO` give the running app a Dock icon and an entry in the app switcher. The menu bar status item remains available. `AppDelegate` owns the note coordinator and status item, installs the responder-chain menus, and flushes storage before termination.

A Dock or Finder reopen from another application brings existing visible notes forward. If every note is hidden, it reopens the most recently active one; if the workspace is empty, it creates a blank note. A Dock click while Scratchpad was already active instead provides an empty note: prefer the current empty note, then another visible empty note, then a hidden empty note, otherwise create a cascaded note. Empty means zero characters; whitespace remains note content. Normal startup still restores each note's saved visibility.

`ReopenRequest` reads the `frnt` boolean in the reopen AppleEvent to distinguish an already-active click from a click that activates the app. This historical Dock event parameter is isolated here because it has no named SDK constant. Reading `NSApplication.isActive` in the delegate alone would confuse those cases when activation precedes event delivery. A missing or malformed flag conservatively retains the reveal behavior. The delegate's `hasVisibleWindows` flag is not used because AppKit does not count `NSPanel` windows there.

The title-bar plus and magnifier are borderless `NSButton`s in a trailing `NSTitlebarAccessoryViewController`, fitting inside the utility panel's original title-bar height. They accept clicks on inactive notes; the plus routes creation through the coordinator. Private APIs are permitted for this personal app, but these controls use public AppKit APIs.

Magnification switches plain text between 13 and 26 points and multiplies the current outer window size by 2 or 0.5. The new origin is `(old.maxX - new.width, old.maxY - new.height)`, so the top-right corner and title-bar controls stay anchored. Minimum outer size scales with magnification so a manually resized enlarged note can still halve cleanly. Selection is preserved and the vertical scroll offset scales with the text. The controller suppresses intermediate resize/editor notifications and sends one update containing magnification, placement, and editor state to the coordinator. New notes always start at normal scale.

An enlargement near the left or bottom edge may extend beyond the display to preserve the requested dimensions and anchor. On an unchanged display, a magnified note restores that exact frame while its top-right controls remain reachable. `NotePanel` uses the public `constrainFrameRect` override to allow this placement, including when AppKit provides no screen during first presentation. Missing or changed displays still use normal placement recovery.

Plus-button creation carries the source note's identity explicitly, so pressing it on an inactive panel still cascades from that panel. Keyboard/menu creation uses the key note or most recently focused visible note. Placement tries the source window's current top-left corner and display with a 22-point cascade offset. The entire new frame must fit within that display's visible frame; otherwise creation uses the chosen home position, or the source display's center if no home has been set. A fitting cascade always takes precedence over the home, including when it exactly touches an edge. With no visible source, the same default applies, using the pointer's display for centering. The default note size is unchanged. Title-bar controls use the system secondary text color and dim to 45% opacity while their window or the app is inactive, without disabling interaction. View opacity is applied explicitly because symbol tinting in the title bar does not reliably preserve a semantic color's alpha.

The menu bar's “Use This Position for New Notes” action captures the current visible note's ID when the menu opens and reads its live window frame when invoked. It remains available when the note loses key status to the menu, but is disabled without a visible source and ignores stale closed/hidden sources. `NoteHomePosition` stores the selected display ID, nearest horizontal/vertical edges, and nonnegative insets from the display's visible frame. Absolute edge distances handle partially offscreen or magnified sources; negative insets clamp to zero. It captures no note size, text, or magnification. Creation resolves the preferred display if connected, otherwise the source note's display or (without a source) the pointer's display, preserving the edge insets and fitting the normal 280 × 220 frame into the usable area. The coordinator passes this resolved home to `WindowPlacement.newNote` as the fallback for an absent source or a cascade that would not fit. Missing or smaller displays do not overwrite the saved home. Only this explicit menu action changes it; ordinary moves, closes, restoration, and display changes cannot. Existing and recently closed notes continue to restore their own placements.

`NoteCoordinator` owns the session model and one `NoteWindowController` per current note, including notes hidden with Hide All. It handles creation, visibility, closing/reopening, stacking, and display changes. `NotePanel` controls native window behavior; `NoteWindowController` configures the plain `NSTextView` and translates editing/window notifications into model changes. UI details can be replaced without changing the storage model.

The close button and ⌘W reach `windowShouldClose`, which snapshots the latest text/editor state, removes the note and its controller from the workspace, and records its close date. Recently Closed stores up to 12 complete note snapshots, ordered newest close date first. It has no live windows. Reopening removes that entry, recreates its original note ID and window at the saved placement, restores selection/scroll, and focuses it. Closing again records a new date. Dock reopening only considers current notes, never Recently Closed.

AppKit does not call `windowShouldClose` for application quit. The termination delegate only flushes the current session; quitting never moves notes into Recently Closed. There is no separate deletion action or confirmation. Show All / Hide All remain visibility operations on current notes.

## Restoration contract

The versioned `Session` records:

- Stable note IDs and unmodified Unicode text.
- Outer window frames in AppKit screen coordinates, display IDs, and previous display visible frames.
- Individual visibility, relative back-to-front order, and the most recently focused note.
- UTF-16 selection ranges and vertical scroll offsets.
- Per-note magnification, including recently closed notes; the saved frame already includes its current scale and is never doubled again at launch.
- Recently closed note snapshots and their close timestamps, with a maximum of 12 and no duplicate IDs across current/history entries.
- An optional home position for newly created notes, independent of current notes and close history.

On an unchanged display arrangement, frames are restored exactly. When a display moves, coordinates are translated relative to its saved visible frame. If a display is missing or smaller, the window is moved/resized onto an available display. Automatic repositioning does not intentionally overwrite the preferred placement; a subsequent user move or resize establishes a new placement.

Panels join all Spaces. This deliberately avoids promising restoration of individual Space assignments, for which macOS does not offer a suitable public API. Native undo history is in memory and is not restored between launches.

Hidden current windows are kept alive for cheap revealing and undo continuity during the same run. Closing releases the window and its undo history; the recoverable snapshot keeps text, placement, selection, and scroll. The oldest history entry is discarded when the limit is exceeded. AppKit document restoration is disabled for note panels so it cannot race the app's own restoration.

## Persistence and recovery

`SessionStore` serializes immutable snapshots on a private dispatch queue. Each text change is enqueued immediately. Window movement, resizing, selection, and scrolling use a 150 ms debounce in common run-loop modes. Deactivation enqueues a snapshot; a normal quit drains the queue and synchronously writes the final editor state.

`SessionFile` writes `session.json` by atomic replacement and keeps the previous validated snapshot in `session.backup.json`. Both files live in the app's private Application Support directory. No user-selected file access is required. The network client entitlement exists only for updates; notes never leave the Mac.

`Scratchpad.entitlements` explicitly preserves the app sandbox for both development and locally installed releases. The installer and release script verify the signed sandbox entitlement, so signing changes cannot silently switch notes to a different Application Support directory. Local installation disables Xcode's additional development entitlements. It also disables the hardened runtime, which would otherwise reject the embedded Sparkle framework in an ad hoc build; published releases keep it enabled.

An interrupted write leaves a complete old or new snapshot. Abrupt termination can still lose an in-flight text change or the last 150 ms of geometry/editor changes; zero loss under forced termination or power failure is not guaranteed. Normal termination flushes all pending changes.

If the primary file is unreadable, a valid backup is loaded, the bad primary is preserved under a unique name before replacement, and the menu reports recovery. If both copies are unreadable, startup stops with Retry/Quit and does not manufacture an empty session over existing data. A future schema version is never overwritten or replaced with an older backup.

Write failures are surfaced through the menu bar icon and a retry action. A failed final flush keeps the app open unless the user explicitly chooses Quit Anyway. The storage schema is versioned; future model changes must include a migration or explicitly reject incompatible data.

Schema version 2 added `recentlyClosed`. `SessionFile` migrates version 1 in memory, preserving every existing note, visibility flag, frame, and editor state, with an empty close history. Previously hidden notes remain current notes: version 1 has no close dates, so migration does not guess which notes belong in a limited history. The next write uses the current schema and retains the prior validated file as a backup. Version 1 backups remain readable; future or unknown versions are still rejected without replacement.

Schema version 3 adds the note's `isMagnified` flag. Versions 1 and 2 migrate in memory to version 3 with missing flags defaulting to false, preserving all current notes, close history, and editor/window state. Subsequent writes use version 3; the previous validated file is retained as the backup, and older backups still migrate on recovery.

Schema version 4 adds optional `newNoteHome`. Versions 1–3 migrate in memory to version 4 with no home configured; migration never infers a preference from existing or closed notes. Current and recently closed notes retain their full state, including version 3 magnification. The next write uses version 4 and retains the prior validated file as the backup; older backups still migrate on recovery. Invalid home edges or nonfinite/negative insets are rejected through the normal recovery path. Future versions remain protected from replacement.

## Updates

`AppDelegate` owns an `SPUStandardUpdaterController` from Sparkle, pinned as a Swift package, and starts it after the notes are restored. Hosted tests never start it. Checks are manual: `SUEnableAutomaticChecks` is off and there is no background schedule. The menu bar command activates Scratchpad before checking because Sparkle only brings background-only apps forward by itself.

The feed is the `appcast.xml` asset of the latest GitHub release. `Scratchpad/Info.plist` holds the Sparkle settings and is merged with the generated Info.plist. The feed and archive must both carry a valid Ed25519 signature for `SUPublicEDKey`, checked before extraction.

A sandboxed app cannot replace itself, so `SUEnableInstallerLauncherService` hands installation to Sparkle's bundled XPC service. The app talks to that installer through the two `mach-lookup` exceptions in the entitlements, named after the bundle identifier. Sparkle asks the app to quit normally, so the usual termination flush saves every note before the bundle is replaced.

## Concurrency

AppKit and mutable session state stay on the main actor. Codable value models and the synchronous file layer are explicitly nonisolated and Sendable. Disk operations are confined to one queue, so an older snapshot cannot overwrite a newer completed write.

## Native API references

- [NSPanel floating behavior](https://developer.apple.com/documentation/appkit/nspanel/isfloatingpanel)
- [Windows available across Spaces](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct/canjoinallspaces)
- [Sparkle in sandboxed apps](https://sparkle-project.org/documentation/sandboxing/)
- [User-initiated window closing versus application quit](https://developer.apple.com/documentation/appkit/nswindowdelegate/windowshouldclose(_:))
