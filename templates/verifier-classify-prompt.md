Supply the missing failure classifications for the named criteria in an existing verifier FAIL. Read the stage card, verdict and verifier log for the recorded evidence. Apply the first applicable class test in item 10 of the verifier prompt, in its stated repair order.

- Stage card: `<<card>>`
- Verdict artefact: `<<verdict>>`
- Verifier log: `<<log>>`
- Criterion IDs: `<<criteria>>`
- Class tests (item 10): `<<rules>>`
- Output file: `<<output>>`

Write only the output file. Use a JSON object with a `criteria` array, one entry for each named ID. Each entry must contain `id`, `failure_class`, `defect_class` and `breaks`. Use one of `environment`, `card`, `oracle` or `implementation` for `failure_class`. Describe the wider defect in `defect_class` and cite the breached card criterion, rule or constraint in `breaks`. Both must be non-empty strings.

Keep the existing verdicts, evidence and criteria as written. Classify only the named IDs from the recorded evidence. Leave the output unwritten if the evidence cannot support a class for every named ID.
