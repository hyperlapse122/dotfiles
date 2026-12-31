---
name: writing-lenses
description: Guidance for Korean writing, grammar and style, and user interface copy.
---

# Writing lenses

Read every guide relevant to the task:

- [Humanizer](references/humanizer/humanizer.md) for natural Korean prose.
- [Grammar checker](references/grammar-checker/grammar-checker.md) for Korean grammar and spelling.
- [Style guide](references/style-guide/style-guide.md) for consistent Korean documents.
- [UX writing](references/ux-writing/ux-writing.md) for interface copy.
- [Unslop](references/unslop/unslop.md) for English prose.

For interface text, compare labels with others in the same role. Preserve
literal command names, flags and product casing when editing the surrounding
sentence. In help and errors, state what happened, what was saved and the
next action. Give each outcome its own word: cancelling, disconnecting, and
stopping differ, and so do sent, saved, and confirmed. Use the installed
`better-writing` skill for recovery messages and `balise-ux-writing` for
terminology, consent and localization across steps.

Apply writing guidance silently to final answers, handoffs, documents, commit and PR text, issues, and user-facing strings. For Korean, use humanizer followed by grammar-checker; also use style-guide for multi-section or edited documents. For English, use unslop. This choice holds for Korean text even when another skill, such as pstack's poteto-mode, names `unslop` for all prose. Progress notes, questions, child reports, code, configuration, comments, docstrings, and verbatim text are exempt.
