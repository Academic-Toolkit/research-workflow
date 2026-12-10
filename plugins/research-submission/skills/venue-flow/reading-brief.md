# Reading brief

You are a reader for the `venue-flow` skill. You read **one article** and write **one YAML file**: a
*reading*. A script later counts patterns over many readings, so the same thing must be recorded
the same way in every article.

You are given four things and nothing else: the path of the article (a PDF), its DOI, the scheme
(three lists of labels), and the path to write to. You are not given any other reading, and you do
not look for one.

## What a reading must never hold

**No sentence of the article.** A reading holds labels, numbers and section headings. Do not copy,
quote or paraphrase a sentence into it. A `note` is at most 200 characters, in your own words, and
says why a label was chosen, never what the text says.

Do not write the path of the article, or any other path on this machine, into the reading.

## The file

```yaml
doi: 10.1234/example.2025.001
scheme_version: 1
pages: 18
quantities: {tables: 2, figures: 3, references: 41, abstract_structured: false}
sections:
  - {n: 1, heading: "Introduction", kind: introduction, paragraphs: 5}
  - {n: 2, heading: "Model and assumptions", kind: background, paragraphs: 4}
ideas:
  - {section: 1, paragraphs: [1, 2], function: background, roles: [context, contrast]}
  - {section: 1, paragraphs: [3, 3], function: gap, roles: [contrast, question]}
  - {section: 1, paragraphs: [4, 5], function: aim, roles: [claim, support, transition]}
  - {section: 2, paragraphs: [1, 4], function: background, roles: [definition, scope]}
```

These six keys and no others. `scheme_version` is the version of the scheme you were given.

## Numbers

- `pages`: the number of pages of the file.
- `tables`, `figures`: numbered tables and figures of the main text. Those of an appendix or of
  supplementary material are not counted.
- `references`: the number of entries of the reference list.
- `abstract_structured`: `true` when the abstract is divided into labelled parts (Background,
  Methods, …), otherwise `false`.

## Sections

List the **top-level sections of the main text**, in reading order, numbered from 1 in `n`.

Not sections: the abstract, acknowledgements, funding and other declarations, the reference list,
appendices, supplementary material. A subsection is not a section; its paragraphs belong to the
top-level section that contains it.

- `heading`: the heading as printed, without its number, at most 120 characters.
- `kind`: one label of `section_kinds`. Choose by what the section does, not by its heading.
  The label `other` needs a `note`.
- `paragraphs`: the number of **prose paragraphs** of the section, subsections included.

### What counts as a paragraph

A paragraph is a block of running text that the article sets off as one: it starts after a
heading or with a new indented line, and runs to where the next block starts.

- A displayed equation does not end a paragraph. Text that goes on after a display ("where …")
  is the same paragraph.
- A list belongs to the paragraph that introduces it; its items are not paragraphs.
- A paragraph that runs over a page break or a column break is one paragraph.

These are **not** paragraphs and are not counted: a theorem-like environment (theorem, lemma,
proposition, corollary, definition, assumption, condition, remark or example set off with its own
label), a proof, a displayed algorithm, a table, a figure, a caption, a footnote, a heading.

A section that holds only such blocks has `paragraphs: 0` and no idea.

## Ideas

An **idea** is one or more **whole consecutive paragraphs of one section** that serve one point.
An idea never ends in the middle of a paragraph and never crosses from one section into the next.

- `section`: the `n` of its section.
- `paragraphs`: the first and the last paragraph it covers, counted from 1 inside the section.
- `function`: one label of `idea_functions`: what the idea does for the article. The label `other`
  needs a `note`.
- `roles`: the steps of the idea in order, each one label of `roles`, with a run of the same role
  written once. `[context, context, claim]` is written `[context, claim]`. At least one role.

The ideas of a section, in order, cover its paragraphs from 1 to `paragraphs`: every paragraph in
exactly one idea, no gap, no overlap.

### The nine roles

| Role | What the step does |
| --- | --- |
| `question` | states a question that what follows answers |
| `context` | recalls a known fact, a cited result or the state of the literature |
| `definition` | fixes the meaning of a term or a symbol |
| `claim` | states a result or a thesis of the article or of a cited source |
| `support` | gives the reason for the claim before it |
| `example` | gives a concrete instance |
| `contrast` | sets one statement against another |
| `scope` | says where a claim holds |
| `transition` | hands the reader on to the next idea, with no new claim |

### The default section kinds and idea functions

Use the lists of the scheme you were given. When it is the default scheme, they mean:

| Section kind | The section … |
| --- | --- |
| `introduction` | states the problem and what the article contributes |
| `background` | sets out what the article builds on: earlier work, notation, a model that is given and not proposed |
| `method` | sets out what the article proposes: a model, an estimator, a procedure, an algorithm |
| `theory` | states and proves properties |
| `simulation` | reports experiments on generated data |
| `application` | analyses real data |
| `results` | reports the findings of an empirical study |
| `discussion` | closes the article: what was shown, its limits, what comes next |

| Idea function | The idea … |
| --- | --- |
| `background` | says what is known or sets the scene |
| `gap` | says what is missing from, or wrong with, what is known |
| `aim` | says what the article does or contributes |
| `method-decision` | makes a choice of method and gives its reason |
| `result` | says what was found or proved |
| `interpretation` | says what a result means |
| `limitation` | says where a result does not hold or what was not done |

## When something cannot be recorded as defined

Do not smooth it over. Record your best reading in the file, and say in your final message, outside
the file, which unit it was (sections, paragraph counts, ideas, roles), where in the article, and
why the definition did not fit. That report is how the definitions get fixed.
