# UX Flows

Design the path before the screen. A flow that ignores the person's actual task
cannot be rescued by layout or copy.

## 1. Start from the task

- Name who arrives, what they are trying to finish, and what tells them they
  are done. Write it as their task, not as the feature.
- Find the shortest path to that outcome. Every extra step, choice, setting, or
  confirmation must earn its place by preventing a real mistake or answering a
  real need; otherwise remove it.
- When a setting needs no decision from the person, choose the value and remove
  the whole path: its menu entry, form, success message, and failure message.
- Default to the common case. Put rare options behind the common path, not in
  front of it.

## 2. Map the flow

For each step, write one line: what the person sees, what they can do, and
where each action leads. Then check:

- **Entry points:** every way someone arrives (link, notification, deep link,
  command, retry), and whether each one has the context it needs.
- **Exits:** finishing, cancelling, going back, and leaving midway. Leaving
  midway keeps their work, or tells them before it is lost.
- **Dead ends:** no step without a next action.
- **Irreversible actions:** confirm only these, at the moment of the action,
  naming what will happen. Prefer undo over confirmation when undo is possible.

For repeated tasks, run the flow twice and interrupt the second run. Check
which choices survive, where work resumes, and what happens if the account
changes. Reuse safe preferences within their scope. Ask for consent again
when the target or consequences change.

For approvals, compare the current target and revision with the preview at
commit time. If either changed, show the difference and request a fresh
decision. Test undo after a later edit so it cannot silently overwrite that edit.

For a connection to a device or service, list discovering, selecting,
confirming, cancelling, disconnecting, and retrying as separate events. Bind a
confirmation to the current connection, and drop it when that connection ends.
Do not promise that cancelling reverses an effect that already happened
elsewhere. Tie each status to an event you can observe: sent, saved on this
device, and confirmed by the other side are different states.

## 3. Structure what they see

- Group by the person's task and vocabulary, not by the data model or the
  team that owns the code.
- Keep navigation shallow and predictable: the same thing lives in one place
  and has one name everywhere.
- Show what matters for the current step first; move the rest to progressive
  disclosure.

## 4. Inventory the states of every step

For each step that loads, saves, or depends on data, decide what the person
sees in each state before building it:

| State | Decide |
| --- | --- |
| Empty | Why it is empty, and the one action that fills it |
| Loading | What stays usable; never show the empty state while the first load is still running |
| Partial | What shows when some data is missing, long, or still arriving |
| Error | What failed, whether their input is kept, and how to retry or recover |
| Success | How they know it worked, and where they go next |
| Offline or slow | What still works, and what waits |
| No permission | What they can do instead, and who can grant access |

Try a second submission while the first is pending. If a form locks during
a permission check, keep the failure message and retry control outside the
locked region. On timeout, reconcile the outcome before repeating a write.

For lists and tables, refresh while a row is selected. Keep the old rows
visible when safe, mark them as updating, and track selection by identity
across sorts. Clear stale rows when access or account changes. Test a missing
value beside zero and a long name beside the row action. For charts, label
the unit, period and denominator before comparing rates or funnel stages.

## 5. Compare alternatives

When the structure is undecided, sketch two or three options that differ in
how the task proceeds, not in styling. Run the same tasks through each, with
the same realistic content, one interrupted action, and one delayed result.
Drop any option that depends on data the product does not have. Choose a
structure before mixing in parts of the others, then check the build itself.

## 6. Command-line and prompt flows

The same rules apply to a CLI, an interactive prompt, or a notification:

- Every interactive prompt has a non-interactive equivalent (flag or
  environment variable) and a safe default; scripts must never hang on a
  prompt.
- Confirm only destructive actions, and offer a flag to skip the confirmation
  in automation.
- Report the outcome: what changed, where, and what to run next. Exit with a
  non-zero status on failure.
- A notification names the event and the action it invites; it never asks for
  attention it cannot justify.

## Hand-offs

- Wording of labels, errors, empty states, and onboarding: the UX writing guide
  in the `writing-lenses` skill.
- Visual treatment of states and screens: the other references in this skill,
  starting with `references/craft-floor.md`.
- AI features, agent asks, and approvals: `references/ai-interaction.md`.
- CLI flags, help, and output conventions: the CLI design guide in the
  `engineering-lenses` skill.
- The project's existing patterns and design system win over this skill.
