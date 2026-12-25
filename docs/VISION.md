# Vision

Scratchpad is a lightweight place to put short-lived text while doing something else. It replaces the incidental scratch-buffer workflow of a full editor with a handful of tiny, pleasant windows.

## Principles

1. **Effortless continuity.** Relaunching should feel like returning to the same desk: the same text in the same windows, in the same places.
2. **No document management.** No Save, Save As, Open, filenames, folders, or unsaved-change prompts in the normal workflow. Storage is automatic and private to the app.
3. **Small and native.** AppKit exclusively. Programmatic UI. Compact panels and familiar macOS text editing, without the weight of a full editor.
4. **A quiet presence.** Small notes, a menu bar control, and a Dock icon while the app is running. No main document window is needed.
5. **Cute and minimalist.** A restrained, friendly visual identity with little chrome. Detailed colors, materials, typography, and interactions will be specified later.

## Initial scope

- Multiple independent plain-text notes.
- Compact, movable, resizable floating panels.
- Menu bar management: create, reveal, hide, and reopen recently closed notes.
- Automatic restoration of text, window frames, visibility, relative stacking order, active note, caret/selection, and scroll position.
- Resilience to ordinary crashes, interrupted writes, and changed display arrangements.

## Outside the initial scope

Rich text, Markdown rendering, syntax highlighting, document saving/export, sync/accounts, tags/folders, sharing, attachments, and a preferences screen. Add features only when they support the scratchpad use case without making it feel like a notes manager.

## Current provisional decisions

- Closing a note or pressing ⌘W removes it immediately without confirmation. There is no separate closed-versus-deleted state or Delete action. Recently Closed retains the 12 most recently closed notes, ordered by close date, and can restore them across relaunches.
- Quitting keeps every current note intact. Show All / Hide All only change current notes' visibility and do not add to Recently Closed.
- Start with a native menu as the management UI.
- Show the app in the Dock while running. A click from another app brings the workspace forward or reopens the most recent note when all notes are hidden. A click while Scratchpad is already active focuses an existing empty note or creates one if necessary.
- Keep a small plus button at the trailing edge of each title bar to create another note without adding a toolbar or increasing the panel height.
- A magnifying glass beside the plus toggles between 13-point and 26-point text, doubling/halving the current outer window width and height around its fixed top-right corner. Magnification is independent per note and persists through relaunch and Recently Closed. Both controls stay compact and dim when inactive.
- New notes cascade 22 points down and right from the note whose plus was pressed, or from the current note for keyboard/menu creation. If the new note would not fit within the display's usable area, use its default starting position instead of wrapping to another edge. Title-bar controls dim with inactive windows and remain clickable.
- “Use This Position for New Notes” in the menu bar menu explicitly sets a home position from the current visible note. With no visible note to cascade from, or when a cascade would not fit, a new note uses that home. Remember the chosen display and offsets from the nearest usable screen edges; if the display is missing, use the source note's display (or the pointer's display without a source) and keep the note visible. Moving, resizing, hiding, or closing notes never changes the home. This sets position only; new notes retain their default size and normal magnification. Until a home is chosen, retain centered placement.
- Default to a 280 × 220 point outer window, resizable down to a 160 × 90 point content area.
- Panels float above ordinary windows and are available across Spaces. There is no per-Space assignment in this version.
- First launch creates one blank note. An intentionally empty or entirely hidden workspace stays that way after relaunch.
- Follow the system appearance and use native controls until the visual direction is provided.
- Distribution is personal, outside the App Store. Private APIs are permitted where they help achieve the intended behavior; keep those uses isolated and documented.
- Release builds install to `/Applications/Scratchpad.app`.
- Publish notarized versions on GitHub Releases. Check for Updates in the app menu and menu bar menu installs them with Sparkle. Checks happen only on request.
- The Dock icon is a ginger cat using a scratching pad, in a sunlit green room. Use the supplied native Icon Composer document without changing its artwork or settings.

## Design questions for later

Panel chrome; note colors/materials; typography; menu versus popover management; default size; whether floating should become optional; whether a global new-note shortcut is useful.

## Decision log

- **2026-09-05:** Establish the AppKit foundation, remove the starter storyboard, and make reliable automatic restoration the first engineering priority.
- **2026-09-05:** Keep the compact panel direction; add Dock presence, a trailing title-bar plus button, and a repeatable release installer for `~/Applications`. Private APIs are explicitly permitted if needed.
- **2026-09-05:** Correct the installer destination to `/Applications`. Repeated Dock clicks while active provide an empty note, reusing an existing blank note before creating another.
- **2026-09-05:** Make closing remove a note and replace Delete with Recently Closed: retain 12 entries in reverse chronological order by close date. Quit preserves the workspace. Reopening restores a note and removes it from the recent list.
- **2026-09-16:** Add a title-bar magnifier that doubles/halves font and window dimensions with the top-right corner anchored. Remember each note's magnification.
- **2026-09-16:** Give Scratchpad a playful paper-pal Dock icon, with editable vector layers and native Icon Composer appearances.
- **2026-10-02:** Replace the paper-pal icon with Nikita's supplied cat icon. Give the GitHub README a matching icon-and-wordmark header, with light and dark appearances.
- **2026-10-02:** Add an explicitly chosen home for new notes when no notes are visible. Keep it independent of note movement and closure, anchor it to the nearest screen edges, and retain cascading from visible notes.
- **2026-11-05:** When a cascaded note would extend beyond the display, use the saved home position or the source display's center. Stop wrapping new notes across screen edges.
- **2026-12-25:** Distribute notarized builds through GitHub Releases and update with Sparkle, matching Nikita's other Mac apps. Keep update checks manual.
