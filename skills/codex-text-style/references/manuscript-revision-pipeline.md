# Academic Manuscript Revision Pipeline

Use this reference for revising an existing paper, thesis, abstract,
introduction, method, result discussion, conclusion, caption, or response.

## Scope and Ownership

- `codex-text-style` owns expression, cohesion, register, terminology, and
  bounded argument diagnosis.
- The author owns new data, new interpretation, changes to causal strength,
  scientific decisions, and unresolved evidence.
- Citation verification belongs to the citation/evidence workflow.
- Locked-template DOCX mutation and rendered page flow belong to
  `codex-exact-word-layout` after the textual revision is approved.

## Whole-to-Local Order

1. Identify the paper's question, method, evidence, result, and boundary.
2. Diagnose section roles: abstract claim chain; introduction gap/contribution;
   method reproducibility; result evidence; discussion interpretation;
   conclusion scope and limitation.
3. Read adjoining paragraphs before changing individual sentences. Keep the comparison where the reader needs it. Merge a second account of the same operation when it adds no condition, result, or interpretation. Preserve context in abstracts and captions that readers use on their own.
4. Revise sentences for concrete subjects, technical verbs, calibrated claims,
   necessary modifiers, and consistent terminology.
5. Recheck protected content and, for DOCX work, hand the approved text to the
   layout owner for run-safe insertion and rendered QA.

Do not force every paragraph into the same pattern. Use the role and evidence
available in that paragraph.

## Protected Content Contract

Preserve unless the user explicitly authorizes a substantive change:

- numerical values, units, conditions, comparison bases, and result direction;
- equations, symbols, variable definitions, figure/table references, and OMML;
- citation keys/numbers, field codes, hyperlinks, bookmarks, and crossrefs;
- technical terms, abbreviations, claim scope, causal strength, uncertainty,
  limitations, and author-approved conclusions.

If a sentence is ambiguous or unsupported, flag it rather than inventing a
mechanism, explanation, comparison, or stronger conclusion.

## Academic Expression Checks

Prefer an evidence-tethered statement over decorative academic language.

- Give the sentence a concrete subject: method, model, parameter, result,
  experiment, mechanism, limitation, or prior study; do not overuse a generic
  "this paper" subject.
- Use technical verbs that describe the actual operation or evidence:
  formulate, derive, construct, quantify, compare, validate, indicate, or
  constrain. Do not replace a precise verb merely to sound elevated.
- State the relation that earns the transition: cause, condition, contrast,
  sequence, or implication. Remove connector chains that add no relation.
- Replace vague success/value language with the supported metric, comparison,
  boundary condition, or engineering decision.
- Keep novelty and applicability claims proportional to the reported evidence.

Do not call prose AI-generated from style alone. Report observable symptoms:
generic value claims, vague agents, decorative modifiers, stacked nouns,
mechanical transitions, uniform sentence cadence, or symmetrical lists that do
not express a real hierarchy or relation.

## DOCX-Safe Revision Handoff

When text is inside an exact-format Word document:

1. Work from a text extract plus the immediate paragraph context.
2. Classify paragraphs as safe text, citation/field-bearing, equation-bearing,
   caption/reference, or layout-sensitive.
3. For safe text, apply a minimal fragment replacement. For protected markup,
   edit only the non-protected text nodes or preserve and verify the complete
   run structure.
4. Compare protected tokens and package invariants after insertion.
5. Run the strongest project QA and inspect the re-rendered pages before
   accepting a compaction or flow improvement.

Never use content polishing as a pretext to erase citations, flatten
superscripts, alter equations, or add unsupported technical detail merely to
fill a page.

## Delivery

Deliver the requested revision. A whole-manuscript polish may use an internal diagnosis; deliver a diagnostic map when the user requests one.

## 中文工科例句

以同领域作者为读者，连读正文和紧邻的图表。先找本段新增的信息，再决定哪句话值得保留。以下数字为教学用例。

| 原文 | 改写或保留 | 判断依据 |
| --- | --- | --- |
| 表2列出了两种方法的求交耗时。如表2所示，在同一网格上，甲、乙两种方法的耗时分别为8 s和3 s。以上结果为后续评价提供了数据支撑。 | 在同一网格上，甲、乙两种方法的求交耗时分别为8 s和3 s（表2）。 | 保留计时对象、比较条件和表号，删去报表开场和空泛收束。 |
| 需要指出的是，本试验仅在低载荷下进行了测量，因此有关结果应在相应条件下理解。低载荷下，振幅减小了12%。 | 在低载荷试验中，振幅减小了12%。 | 限定随结果出现一次。若原文另有高载荷下的相反结果，两种工况均须交代。 |
| 两组均值相差2 μm，差异无统计学意义。 | 原样保留。 | 删掉后半句会改变读者对组间差异的判断。 |

结果段可在报告测量值后自然结束。方法段按实际操作衔接；不要为了读起来更顺而补写原文没有的机制。中英文摘要可各自调整语序，但每个数值须保留对应的对象、基准和结论强度。

GitHub design references: [engineering paragraph editing](https://github.com/cmyhj/chinese-academic-humanizer/blob/main/references/deep-editing-workflow.md), [directness and scope](https://github.com/tangyixiao/clear-human-writing/blob/main/references/directness-and-scope.md), [anti-defensive writing](https://github.com/Kiterlin/anti-defensive-writing/blob/main/SKILL.md), [Chinese polish and protected-content comparison](https://github.com/DawnJson/zh-paper-polish/blob/main/SKILL.md).
