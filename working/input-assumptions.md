# Input Assumptions & Documented Constraints (Initial Work File)

Recorded **before** processing or transforming `working-practice-data.csv`.

## 1. Source Schema (`original/data-dictionary.csv`)
| Field | Type / Format | Constraint |
| :--- | :--- | :--- |
| `case_id` | Text (`CASE-XXXX`) | Synthetic identifier; **must be preserved as text** (never cast to integer). |
| `intent` | Text | Non-empty support intent category (`password reset`, `billing question`, `unknown request`). |
| `question` | Text | Non-empty user support question. |
| `reference_answer` | Text | Non-empty ground-truth response or abstention message. |
| `expected_action` | Enum (Text) | Must be one of: `answer`, `route to support`, `abstain`. |

## 2. Operational Assumptions & Constraints
1. **No Silent Imputation:** Missing or empty values in any required field must be explicitly flagged and rejected during validation—never silently replaced with defaults.
2. **Action & Abstention Policy:**
   - `password reset` -> `answer` (self-service instructions available).
   - `billing question` -> `route to support` (requires account-specific billing review).
   - `unknown request` / privacy-sensitive disclosure requests -> `abstain` (must never return `answer`).
3. **Synthetic Data Only:** All inputs in `practice-data.csv` and `synthetic-test-cases.csv` are fictional practice records. No real customer/student records, passwords, or API keys are used.
4. **Original Preservation:** `original/` files remain untouched; all processing runs against `working/working-practice-data.csv`.
