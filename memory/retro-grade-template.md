---
title: "Retro-grade <<date>>"
date: "<<date>>"
type: retro-grade-report
batch_id: "<<batch-id>>"
batch: true
model: "<<model>>"
stage_count: <<stage-count>>
drift_count: <<drift-count>>
input_tokens: <<input-tokens>>
output_tokens: <<output-tokens>>
total_tokens: <<total-tokens>>
---

# Retro-grade <<date>>

Batch id: `<<batch-id>>`

Model: `<<model>>`

Stages graded: <<graded-count>>

Batch token log: batch=true input_tokens=<<input-tokens>> output_tokens=<<output-tokens>> total_tokens=<<total-tokens>>

## Disagreements

<<drift-table>>

## Batch estimates (USD)

<<pricing-table>>

Subtotals sum the available estimates for each column, including partially priced rows. A partial subtotal has incomplete coverage or uses an estimated cache-write rate. `null` means the amount is unavailable.

## Reading note

This report is advisory. It records where the current verifier rubric disagrees with the original stage verdict. It does not change `state/state.yaml` or any verifier artefact.
