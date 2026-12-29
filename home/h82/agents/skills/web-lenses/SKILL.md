---
name: web-lenses
description: Guidance for web platform, React, interface design, and browser testing work.
---

# Web lenses

For HTML, CSS, web UI, and browser JavaScript, read modern web guidance first, alongside the other applicable guides. Apply the design-lenses craft floor to every UI edit. For new screens, use frontend-design for visual direction and apply the other guidance within that direction.

Read every guide relevant to the task before starting:

- [Modern web guidance](references/modern-web-guidance/modern-web-guidance.md) for HTML, CSS, and browser JavaScript.
- [Frontend design](references/frontend-design/frontend-design.md) for visual direction.
- [Web design guidelines](references/web-design-guidelines/web-design-guidelines.md) for interface review.
- [React best practices](references/vercel-react-best-practices/vercel-react-best-practices.md) for React performance.
- [React composition patterns](references/vercel-composition-patterns/vercel-composition-patterns.md) for component APIs.
- [Playwright best practices](references/playwright-best-practices/playwright-best-practices.md) for browser tests.

For control semantics, use the installed `dxe-semantic-html-first` skill.
For accessibility regressions, compare the same task before and after the
change. Record focus order, accessible names, roles and announced state as
the user opens, submits and closes the control. Use `screen-reader-testing`
for manual checks. Distinguish what the accessibility tree exposes from
what a screen reader actually announced.

For responsive panes, find where the longest label and its action stop
fitting together. Test just above and below that width with zoom and a
keyboard. Check that focus stays on the same item when panes collapse.
Size a component that appears in several panes with a container query, and test
it in its narrowest pane. Keep viewport queries for the page layout.

When you check a page in a browser, read its console errors and failed requests,
and match the visible result with the response behind it. Report emulated phone
widths separately from checks on a real device.

For failed downloads, inspect the generated file before testing delivery.
Open the saved file on the target device and compare its contents with the
requested items. Simulate one failed item and a cancelled save. Report
partial exports separately and never infer a successful save from a click.

For TanStack, tRPC, or another dependency that ships its own skills, open `project-skills` in the package you are changing.

For UI flows and states, also read the separate design-lenses entry. For interface copy, read writing-lenses.
