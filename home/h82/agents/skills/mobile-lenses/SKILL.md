---
name: mobile-lenses
description: Design and test mobile gestures, adaptive layouts and native sheets on iOS and Android. Build, debug or tune Expo and React Native apps, including Expo Router web routes, animation, networking and migrations.
---

# Mobile lenses

## Native interactions

Use the iOS or Android guide in `design-lenses` for platform conventions.
For Apple controls and presentation, consult the installed `apple-design` skill.

- Resize the window or fold the device with a field focused. Preserve the draft,
  selected item and scroll position. At large text sizes, stack labels and values
  before shrinking a touch target. Check the keyboard and safe areas together,
  including the side insets of a folded phone. Change the text size while the
  field is still focused and check that the field and its action stay reachable.
- For a sheet, open item A, cancel an edit, then open B. Keep the draft local
  to the presented item and verify that B never shows A's values. Commit only
  on save when the sheet offers an explicit cancel action.
- For a drag inside a scrolling view, test scrolling across the handle, release
  outside the target and system cancellation. Restore the last committed position
  on cancellation. Provide a visible tap action for the same outcome and verify
  it with reduced motion enabled.
- For a permission, decline it, grant it later in system settings, then return
  to the app. Read the permission again on return, show the result of the grant,
  and keep a visible route to settings while it is missing.
- Give a disabled action a visible reason and the step that enables it.
- Read the accessibility tree after the screen settles. A row that only shows
  information must not be announced as a button, and a status change must be
  announced without moving focus.

## Expo and React Native

A SwiftUI `Form` or `List` that fills the screen can collapse in a `Host` with
`matchContents`. Give that `Host` an explicit size or set
`useViewportSizeMeasurement`. Keep `matchContents` for a single control.

Read the reference for the part of the app you are changing. Open additional
references when the task crosses areas.

| Work | Upstream name and reference |
| --- | --- |
| Expo screens, styling, layout, media, visual effects, and local storage | [expo-native-ui](references/expo-native-ui/expo-native-ui.md) |
| Theme tokens for color, type, spacing, and native components | [expo-design-system](references/expo-design-system/expo-design-system.md) |
| Native SwiftUI or Compose controls through `@expo/ui`, including pickers, menus, and sheets | [expo-ui](references/expo-ui/expo-ui.md) |
| Expo Router routes, stacks, tabs, links, headers, and route modals | [expo-router](references/expo-router/expo-router.md) |
| Animations, transitions, gestures, keyboard motion, and haptics | [expo-animation](references/expo-animation/expo-animation.md) |
| Fetching, caching, offline behavior, and data loaders in Expo | [expo-data-fetching](references/expo-data-fetching/expo-data-fetching.md) |
| Expo SDK upgrades and dependency migrations | [expo-upgrade](references/expo-upgrade/expo-upgrade.md) |
| React Native lists, rendering, native performance, and monorepos | [vercel-react-native-skills](references/vercel-react-native-skills/vercel-react-native-skills.md) |

Resolve an upstream skill name through this table, including when another
reference asks you to load it. Resolve a reference's `SKILL.md` mentions to its
own renamed entry in the table. Resolve other relative paths from the file that
mentions them.
