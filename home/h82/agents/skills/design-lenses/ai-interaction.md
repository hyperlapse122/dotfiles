# AI Interaction Review

Judge an interface where a person works with an AI system: chat, generative
UI, agent approvals and notifications, co-creation tools. Use it to design one
candidate or to compare several. The rows are prompts for judgment, not a
checklist to tick: a row that does not apply is marked N/A with one line of
reason.

## 1. Frame the review

Before scoring, write three lines:

- **Person and task:** who uses it and what they are trying to finish.
- **AI's job:** what the system decides, generates, or does on their behalf,
  and what it costs the person when that is wrong.
- **Scenarios:** two to four concrete runs to judge, including at least one
  where the AI is wrong and one where the agent needs a decision.

Whoever commissions the review writes the frame and hands it to every
reviewer, so all candidates are scored against the same scenarios. When a
candidate's material cannot show a scenario, say so: that run is evidence to
collect, not a defect.

Start with the rows for the surface, then skim the rest for anything that
applies:

| Surface | Start with |
| --- | --- |
| Agent approvals and notifications | A1–A6, B3, H10, P4 |
| Chat or co-creation | H1, H2, H9, H11, P3 |
| Generative UI | B1, B4, H4, H8, C1–C3 |

## 2. Score each row

For each row give a verdict and its evidence.

| Verdict | Meaning |
| --- | --- |
| Pass | The evidence shows the behavior in every scenario where it applies |
| Partial | It holds in some scenarios or for some of the row's clauses, not all |
| Fail | The evidence shows the failure, or a scenario exercises the row and the behavior is missing |
| Unknown | No scenario or material exercises the row; name the evidence that would settle it |
| N/A | The row does not apply; say why in one line |

Evidence is something another reviewer can check: a screenshot path, a
recorded run, a transcript excerpt, or a `file:line`. A Pass or Fail without
evidence is Unknown. Observed behavior outranks a design note or spec: mark a
verdict that rests only on a spec with `(spec)`.

Give each Fail and Partial a severity:

- **Blocker:** the person loses work or data, an irreversible action happens
  without their consent, or they are stuck with no way forward.
- **Major:** the task finishes, but with avoidable effort, confusion, or risk.
- **Minor:** polish; the task and the person's trust are unaffected.

One root cause, one row. When a single defect fails several rows, score it on
the most specific row and have the others cite that row instead of counting it
again.

## 3. Rubric

### B. Baseline usability (Nielsen)

| ID | Check | Common failure |
| --- | --- | --- |
| B1 | The person can see what the system is doing now, including while the AI works | Spinner with no stage, no progress, and no way to tell a stall from slow work |
| B2 | Labels and concepts use the person's words, not model or pipeline terms | "Tokens", "context", "tool call" shown to people who never asked |
| B3 | Every AI action can be stopped, undone, or left without losing work | Stop button that discards the partial result |
| B4 | The same thing looks and behaves the same everywhere | Two different approval widgets for the same kind of ask |
| B5 | The design prevents the likely mistake rather than reporting it after | Send enabled while required context is still uploading |
| B6 | Options and context are visible when needed, not recalled from memory | Person must remember which earlier message a follow-up refers to |
| B7 | Frequent users have shortcuts that do not burden new ones | Every routine approval needs three clicks |
| B8 | Each screen shows only what the current step needs | Raw reasoning, logs, and output in one undifferentiated stream |
| B9 | Errors say what failed, in plain words, and how to recover | "Something went wrong" with no retry and lost input |
| B10 | Help is findable at the point of need | Capabilities explained only in an external doc |

### H. Human-AI interaction (Microsoft HAX)

| ID | Phase | Check | Common failure |
| --- | --- | --- | --- |
| H1 | Initially | The person can tell what the AI can do | Empty prompt box with no capability cues |
| H2 | Initially | The person can tell how reliable it is | Uniform confident tone for guesses and facts |
| H3 | During | AI acts or interrupts at a moment that suits the task | Suggestion pops over the field the person is typing in |
| H4 | During | What the AI shows fits the current context | Generic answer that ignores the open file or selection |
| H5 | During | Tone and behavior fit the social setting | Chatty filler in a terse professional tool |
| H6 | During | Output avoids reinforcing unfair stereotypes | Generated personas default to one gender per role |
| H7 | When wrong | Invoking the AI on demand is quick | Feature reachable only from a buried menu |
| H8 | When wrong | Dismissing or ignoring it is quick | Suggestion that must be closed before work continues |
| H9 | When wrong | Correcting its output is quick and keeps the rest | Fixing one field regenerates the whole answer |
| H10 | When wrong | When unsure, it narrows scope or asks instead of guessing | Agent proceeds on an ambiguous instruction and edits the wrong file |
| H11 | When wrong | The person can see why it did what it did | Action taken with no visible source, rule, or reason |
| H12 | Over time | It remembers recent interactions where that helps | Person repeats the same preference every session |
| H13 | Over time | It adapts to the person's behavior | Same rejected suggestion offered again |
| H14 | Over time | Changes to its behavior are gradual and not disruptive | Update moves controls the person relied on |
| H15 | Over time | Feedback can be specific, not only thumbs up or down | No way to say which part was wrong |
| H16 | Over time | The person can see the consequence of their actions on the AI | Feedback disappears with no sign it changed anything |
| H17 | Over time | Global settings control what the AI may do | Autonomy level set per request only |
| H18 | Over time | The person is told when the AI's abilities or rules change | Silent model change alters output style |

### P. People + AI (Google PAIR), rows HAX does not already cover

| ID | Check | Common failure |
| --- | --- | --- |
| P1 | AI is the right tool for this need, and the non-AI path stays available | Deterministic task wrapped in a chat interface |
| P2 | Onboarding sets a mental model that matches how the AI really behaves | Demo implies perfect recall that the product lacks |
| P3 | Trust is calibrated: the person can check the output where the stakes are high | Sources hidden for factual claims the person will act on |
| P4 | Automation level matches the stakes; high-stakes steps stay with the person | Agent sends, pays, or deletes without review |
| P5 | Failure degrades gracefully, with a path to a person or a manual method | Dead end after the AI says it cannot help |

### C. Choice

| ID | Check | Common failure |
| --- | --- | --- |
| C1 | Each decision shows few options, sized to the person's expertise | Twelve generated variants with no grouping for a first-time user |
| C2 | One option is marked as recommended, with its reason; a sensible default exists | Equal-weight options and the person must work out the trade-off |
| C3 | More options stay reachable for experts without being in front of everyone | Only three choices, no way to see the rest |

Choice overload is real only under some conditions. A meta-analysis found an
average effect near zero, with overload more likely when people lack prior
preferences or expertise. Judge C1 by who decides, not by a fixed number.

### A. Agent asks and notifications

| ID | Check | Common failure |
| --- | --- | --- |
| A1 | The agent asks only when it is blocked: an irreversible, outward-facing, or genuinely ambiguous decision | Asks permission for reversible, routine steps |
| A2 | Asks are batched at natural boundaries, not drip-fed | Five sequential pop-ups for one task |
| A3 | Each ask stands on its own: what is being decided, why, and what was found | "Proceed?" with the context in a log the person cannot see |
| A4 | Each ask offers concrete options and a recommendation | Open-ended question that pushes the design work back to the person |
| A5 | Each ask states what is reversible and what happens if the person does not answer | Agent stalls indefinitely, or acts on silence without saying so |
| A6 | After the decision, the agent reports what it did and where | Approval vanishes with no outcome shown |

A1 and H10 meet at cost: ask when acting wrongly would be costly or hard to
undo, and act, then report, when it is cheap to reverse.

## 4. Compare candidates

1. Score every candidate on every row, against the same scenarios.
2. Any blocker, from a Fail or a Partial, rules a candidate out until fixed.
3. Then compare the Fails and Partials, by root cause and severity, on rows
   that are neither N/A nor Unknown for any candidate. Do not sum scores into
   one number; list the rows where candidates differ.
4. Recommend one candidate, name the rows that decided it, and list the fixes
   it still needs and the Unknown rows worth settling before it ships. Graft a
   strong row from a losing candidate when it is cheap.

## 5. Run a review panel

- Reviewers who built a candidate do not score it. Use at least two
  independent reviewers, ideally on different model families.
- Give each reviewer the frame from section 1, the candidates under neutral
  labels (A, B, C), and this file. Not the builder's rationale or the
  favored option.
- Each reviewer scores alone first, with evidence per row.
- Resolve a disagreement by evidence: each side points to the screenshot,
  run, or line behind its verdict. If the evidence does not settle it, run
  the scenario again and record what happens. Do not vote.
- The final report lists every row with its agreed verdict and evidence, the
  disagreements and how each was settled, and the recommendation.

## Hand-offs

- Flow, state inventory, and confirmation rules: `references/ux-flows.md`.
- Visual quality floor: `references/craft-floor.md`.
- Wording of asks, errors, and labels: the UX writing guide in the
  `writing-lenses` skill.
- The project's own design system and patterns win over this rubric.

## Sources

Summarized in our own words; no text is quoted. Accessed 2026-12.

- Nielsen Norman Group, "10 Usability Heuristics for User Interface Design".
  https://www.nngroup.com/articles/ten-usability-heuristics/
- Amershi et al., "Guidelines for Human-AI Interaction", CHI 2019, and the
  Microsoft HAX Toolkit. https://www.microsoft.com/en-us/haxtoolkit/ai-guidelines/
- Google PAIR, People + AI Guidebook (CC BY-NC-SA 4.0).
  https://pair.withgoogle.com/guidebook/
- Iyengar & Lepper, "When Choice Is Demotivating", JPSP 2000.
  https://doi.org/10.1037/0022-3514.79.6.995
- Scheibehenne, Greifeneder & Todd, "Can There Ever Be Too Many Options?",
  JCR 2010. https://doi.org/10.1086/651235
