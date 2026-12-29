---
name: design-lenses
description: "Design or review interfaces and user flows, including screens, CLIs, prompts, and notifications. Read every reference that applies."
---

# Design Lenses

The UX flow guide and the AI interaction rubric are maintained here. The other references come from impeccable
(Apache-2.0, see `LICENSE` and `NOTICE.md`) and are installed unchanged. Read every reference that
matches the work, apply them, then check the result against each before calling the work done.

## Pick the references

| Work | Read |
| --- | --- |
| User flows, navigation, and states for screens, CLIs, prompts, or notifications | `references/ux-flows.md` |
| Chat, generative UI, agent approvals and asks, co-creation, or comparing AI interface prototypes | `references/ai-interaction.md` |
| Any UI edit, however small: the quality floor and absolute bans | `references/craft-floor.md` |
| Surface whose visitor is doing a task (app UI, dashboard, settings, tools) | `references/mode-operate.md`, `references/operate.md` |
| Surface that must persuade (landing, pricing, marketing) | `references/mode-persuade.md` |
| Surface that must be read (docs, articles, changelogs) | `references/mode-read.md` |
| Spacing, grouping, reading order, hierarchy | `references/layout.md` |
| Type scale, fonts, hierarchy in text | `references/typeset.md` |
| Color as hierarchy and meaning | `references/colorize.md` |
| Motion and transitions | `references/animate.md` |
| Too loud | `references/quieter.md` |
| Too bland | `references/bolder.md` |
| Too much on screen, or a setup step that may not be needed | `references/distill.md` |
| Moments of character | `references/delight.md` |
| Final pass before shipping | `references/polish.md` |
| Errors, edge cases, long or missing data, i18n | `references/harden.md` |
| First run, empty states, activation | `references/onboard.md` |
| Labels, errors, and other interface text | `references/clarify.md` |
| Other screen sizes, devices, or platforms | `references/adapt.md`; native apps also `references/adapt.native.md` |
| iOS or Android conventions | `references/ios.md`, `references/android.md` |
| Accessibility, performance, and responsive checks | `references/audit.md`; native apps `references/audit.native.md` |
| Slow interface | `references/optimize.md` |

## Focused reviews

Use the installed `dxe-intentional-craft` skill when the intended outcome is
unclear. For an explicit review of a change, use `interface-review`. For a
whole screen, `better-interface` selects the relevant checks. For a single
issue, go directly to `better-layout`, `better-typography`, `better-colors`,
`better-ui`, `better-motion` or `better-accessibility`. Use
`emilkowalski-motion` to tune an existing transition.

## Small marks and illustration

Judge a mark or icon at the smallest size the product shows it, beside its
label, before refining the large version. The silhouette must identify it there
in one color, and again on light and dark backgrounds. Remove a detail that
closes up or turns into a dot. Keep detailed illustration on surfaces with room
for it, and out of forms and dense task areas. For Apple app icons, also read
the icon references in `apple-design`.

## Check the result

Run `impeccable detect <changed-dir>` on the affected UI source before calling the work done.
File detection runs offline. Use it as a project check or in CI, outside per-edit hooks.

For a rendered web UI in a CLI session, point `agent-browser` at an already
provisioned Chrome executable and a local page. Use a fresh session and
temporary profile. Set the viewport, run a targeted measurement, then capture
one viewport screenshot. `CHROME_EXECUTABLE` is not set by default: set it to
`$(command -v google-chrome-stable)` on Linux, or to
`/Applications/Google Chrome.app/Contents/MacOS/Google Chrome` on macOS.
Replace the sample URL and measurement with the page
and behavior under review.

```bash
tmp=$(mktemp -d)
session=$(basename "$tmp" | tr '.' '-')
agent-browser --session "$session" --profile "$tmp/profile" \
  --executable-path "$CHROME_EXECUTABLE" open http://127.0.0.1:3000/
agent-browser --session "$session" set viewport 1280 800
agent-browser --session "$session" eval 'document.documentElement.scrollWidth - innerWidth'
agent-browser --session "$session" screenshot ./viewport.png
agent-browser --session "$session" close
rm -r -- "$tmp"
```

## What not to follow

These references assume impeccable's full workflow. The packaged `impeccable detect`
command above is available. Skip steps that do any of the following.

- Run `npx impeccable` or a script under `<skill-base-dir>/scripts/`.
- Read, create, or update `PRODUCT.md`, `DESIGN.md`, a design sidecar, surface briefs, or critique snapshots.
- Rely on impeccable's detector hook, live mode, pins, or a command other than `impeccable detect`.
- Spawn an impeccable agent, such as `impeccable-motion-reviewer`.
- Link to a reference outside `references/`.

Keep the judgment those steps carry: where a lens says to read `DESIGN.md`, read
the project's own design system, tokens, and neighboring screens instead.

## Precedence

- The project's design system, components, and tokens win over every lens.
- Interface copy follows the UX writing guide in the `writing-lenses` skill over
  `clarify.md`; flows and state inventories follow `references/ux-flows.md`; CLI
  output follows the CLI design guide in the `engineering-lenses` skill.
