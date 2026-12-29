---
name: mobile-lenses
description: Design and test mobile gestures, adaptive layouts and native sheets on iOS and Android. Build, review or tune native SwiftUI and Jetpack Compose UI. Build, debug or tune Expo and React Native apps, including Expo Router web routes, animation, networking and migrations.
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

## SwiftUI

Check the deployment target and Xcode version first. Keep the target, and guard
newer APIs with `#available`.

| Work | Upstream name and reference |
| --- | --- |
| Reviewing SwiftUI code for current APIs, data flow, navigation, accessibility, localization, and resizing | [swiftui-pro](references/swiftui-pro/swiftui-pro.md) |
| Building views and components: tabs, navigation stacks, sheets, lists, forms, async state, and previews | [swiftui-ui-patterns](references/swiftui-ui-patterns/swiftui-ui-patterns.md) |
| Liquid Glass on iOS 26 and later, with a fallback for earlier versions | [swiftui-liquid-glass](references/swiftui-liquid-glass/swiftui-liquid-glass.md) |
| Slow rendering, janky scrolling, or excess view updates, including Instruments profiling | [swiftui-performance-audit](references/swiftui-performance-audit/swiftui-performance-audit.md) |

On a Mac with Xcode, also use the Xcode skills installed beside this one.
Apple's guidance wins where they disagree about an API.

## Jetpack Compose

Check the Compose, Material 3 and Navigation versions first. Ask before you add
an experimental API, raise the target SDK, or migrate navigation.

| Work | Upstream name and reference |
| --- | --- |
| State ownership, hoisting, effects, and Flow collection | [compose-state-and-effects](references/compose-state-and-effects/compose-state-and-effects.md) |
| Reusable component APIs: modifiers, slots, and optional content | [compose-component-design](references/compose-component-design/compose-component-design.md) |
| Choosing and reviewing an animation API | [compose-animations](references/compose-animations/compose-animations.md) |
| Keyboard, D-pad, TV, and initial focus | [compose-focus-navigation](references/compose-focus-navigation/compose-focus-navigation.md) |
| UI tests, screenshot tests, semantics, and previews | [compose-ui-testing-patterns](references/compose-ui-testing-patterns/compose-ui-testing-patterns.md) |
| Diagnosing one recomposition or skipping problem | [compose-performance](references/compose-performance/compose-performance.md) |
| Auditing a screen for jank: state reads, layout, lazy lists, animation, and allocation | [jetpack-compose-performance](references/jetpack-compose-performance/jetpack-compose-performance.md) |
| Tablets, foldables, desktop windows, multi-pane layouts, and state across resizing | [adaptive](references/adaptive/adaptive.md) |
| System bar, cutout, and keyboard insets | [edge-to-edge](references/edge-to-edge/edge-to-edge.md) |
| Navigation 3 back stacks, scenes, deep links, and migration from Navigation 2 | [navigation-3](references/navigation-3/navigation-3.md) |

The two performance references disagree about `ImmutableList` and stability
annotations. Follow `jetpack-compose-performance`: keep `List` and existing
annotations unless a measurement shows that changing them helps.

## Expo and React Native

A SwiftUI `Form` or `List` that fills the screen can collapse in a `Host` with
`matchContents`. Give that `Host` an explicit size or set
`useViewportSizeMeasurement`. Keep `matchContents` for a single control.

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

## Using the references

Read the reference for the part of the app you are changing. Open additional
references when the task crosses areas.

Resolve an upstream skill name through these tables, including when another
reference asks you to load it. A skill that no table lists is not installed:
go on without it, and do not run a command that installs one. Resolve a
`SKILL.md` mention, such as `../compose-animations/SKILL.md`, to the renamed
entry of the skill it names. Resolve other relative paths from the file that
mentions them.
