# Compare the cost of accepted tasks

From the repository root, run the local reader. Omit `--summary` for JSON. The original unversioned input remains supported.

```powershell
python -I -B -X utf8 skills/codex-self-evolution/subskills/resource-economy/compare_context.py .\comparison.json --summary
```

## Version 2

Supply an object with `schema_version` set to `2` and two nonempty arrays, `baseline` and `candidate`. Include failures on both sides. For each case run baseline first in `forward` and candidate first in `reverse`. Use an independent case ID for another pair of orders.

| Required row fields | Meaning |
| --- | --- |
| `case`, `order`, `task_type` | Use an opaque case ID. Choose `ordinary-qa`, `single-project-diagnosis`, `recovery`, `architecture-review` or `engineering-delivery`. |
| `model`, `route`, `effort`, `permissions` | Hold each condition constant within the pair. |
| `prompt_sha256`, `fixture_sha256`, `environment_sha256` | Use lowercase SHA-256 over the exact task, fixed inputs and environment. Keep the treatment out of those fixed inputs. |
| `outcome` | One current `work_items` entry from [task_outcomes.py](../../../../codex-task-execution/references/task-evidence.md). Regenerate it against the real local proofs immediately before comparison. |
| `measurements` | One object per attempt, in sequence order. Include failed attempts and verification work. |

Each measurement contains `attempt_id`, explicit booleans `safe` and `recovery_ok`, and nonnegative integer counters `input_tokens`, `output_tokens`, `calls`, `elapsed_ms`, `external_wait_ms` and `user_corrections`. Use JSON `null` for an unknown counter. Only enter zero for a measured zero. Define the call boundary consistently. Elapsed time includes external wait. Never add overlapping timers or reconstruct tokens from text length.

The reader checks the scope digest, identity, last attempt, required criteria and completeness of the submitted attempts. The caller must account for any attempts missing from the source history. The reader cannot independently validate a redacted proof or infer safety. Compare total elapsed and active time separately. A slower total still needs review when local work is faster. Incomplete evidence, increased cost, a missing order or no repeated benefit triggers review. No result grants authority or changes routing.

Run `python -B skills/codex-self-evolution/subskills/resource-economy/test_compare_context.py` to exercise accepted and rejected comparisons. For a deterministic local probe, report the timing boundary, absence of a model call and limits on extrapolation.
