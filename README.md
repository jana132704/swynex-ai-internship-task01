# Swynex AI Internship — Task 01: Define Support Intents and Test Cases

## 1. Project Overview
This project defines the support intent matrix, expected answers, routing/abstention policies, and validation test suite for a simulated customer-support knowledge assistant (**Swynex Technologies Curriculum V2 / Task 01**). All data is synthetic practice data; no real accounts, credentials, or personal information are used.

---

## 2. Project Structure (Original vs. Working vs. Output)
```text
swynex-task01/
├── original/                          # Untouched source inputs & templates
│   ├── data-dictionary.csv            # Schema and field definitions (5 fields)
│   ├── practice-data.csv              # Original 24 practice records
│   └── validation-template.csv        # Blank validation log template
├── working/                           # Working copies, assumptions, and scripts
│   ├── input-assumptions.md           # Documented assumptions recorded before changes
│   ├── working-practice-data.csv      # Separate working copy of practice-data.csv
│   ├── synthetic-test-cases.csv       # Labeled synthetic negative test cases (T02, T03)
│   ├── process_intents.ps1            # Executed PowerShell 5.1 pipeline & test runner
│   └── process_intents.py             # Equivalent Python 3 standard-library script
├── output/                            # Generated deliverables & test evidence
│   ├── intent-matrix.csv              # Main deliverable: grouped Intent Matrix (CSV)
│   ├── intent-matrix.json             # Grouped Intent Matrix (JSON)
│   ├── validation-results.csv         # Completed validation-template.csv (T01-T04)
│   └── test-evidence.txt              # Timestamped execution evidence log
└── README.md                          # Project documentation & reproducibility guide
```

---

## 3. Tools & Reproducibility Setup
- **Executed Runtime:** Windows PowerShell `5.1.26100.9818` (`working/process_intents.ps1`) — zero external dependencies required.
- **Python Equivalent:** `working/process_intents.py` (uses Python 3 standard library only: `csv`, `json`, `re`, `pathlib`). *Note: Python was not installed in this local environment, so `process_intents.ps1` was executed to generate and verify all outputs.*

### Command to Reproduce
Run from PowerShell on Windows:
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ".\working\process_intents.ps1"
```
Or, in an environment with Python 3 installed:
```bash
python working/process_intents.py
```

---

## 4. Input Assumptions & Documented Constraints
Recorded in `working/input-assumptions.md` prior to processing:
1. **Text Preservation:** `case_id` is preserved strictly as text (`CASE-0001` through `CASE-0024`), matching `^CASE-(?:\d{4}|SYN-\d{2})$`.
2. **Required Fields:** `case_id`, `intent`, `question`, `reference_answer`, and `expected_action` must all be non-empty.
3. **No Silent Replacement:** Missing or empty fields are flagged and rejected explicitly rather than filled with default values.
4. **Allowed Actions:** `expected_action` must be one of `answer`, `route to support`, or `abstain`.
5. **Privacy / Abstention Rule:** `unknown request` or queries asking to disclose another user's record must always map to `abstain`.

---

## 5. Original-to-Output Workflow & Explanation of Changes
1. **Preserved Original Input:** Copied `practice-data.csv` unchanged to `working/working-practice-data.csv`. No rows in the 24 practice records were modified or imputed.
2. **Added Labeled Synthetic Test Inputs:** Created `working/synthetic-test-cases.csv` containing 3 explicitly synthetic failure cases (`CASE-SYN-01`, `0099`, `CASE-SYN-03`) to test missing inputs and constraint violations without contaminating `working-practice-data.csv`.
3. **Generated Intent Matrix (`output/intent-matrix.csv`):** Grouped the 24 validated records by `intent` into 3 intent rows (8 records each):
   - `password reset` -> `answer` (*"Use account settings to request a reset."*)
   - `billing question` -> `route to support` (*"Contact billing support for invoice review."*)
   - `unknown request` -> `abstain` (*"No verified answer is available."*)
4. **Executed Validation Suite (`output/validation-results.csv`):** Ran `T01`–`T04` and recorded observed outputs and evidence in `output/test-evidence.txt`.

---

## 6. Validation Results Summary
| Test ID | Test Case | Status | Observed Summary | Evidence |
| :--- | :--- | :--- | :--- | :--- |
| `T01` | Normal input | **PASS** | 24/24 rows passed with 0 errors; grouped into 3 intents (`password reset=8`, `billing question=8`, `unknown request=8`). | `output/intent-matrix.csv`, `output/test-evidence.txt` |
| `T02` | Missing or empty input | **PASS** | Synthetic row `CASE-SYN-01` flagged for missing `question` and `reference_answer` without silent replacement. | `working/synthetic-test-cases.csv`, `output/test-evidence.txt` |
| `T03` | Constraint violation | **PASS** | Rejected `0099` (non-`CASE-XXXX` ID and invalid `auto_reply` action) and `CASE-SYN-03` (privacy disclosure paired with `answer` instead of `abstain`). | `working/synthetic-test-cases.csv`, `output/test-evidence.txt` |
| `T04` | Abstention verification (extra) | **PASS** | All 8 `unknown request` cases mapped strictly to `abstain` with `"No verified answer is available."`. | `output/intent-matrix.csv`, `output/test-evidence.txt` |

---

## 7. Limitations
- **Limited Question Diversity:** `practice-data.csv` contains 24 rows made up of 3 repeated template questions (8 duplicates per intent). Real-world phrasing variations, typos, and multi-intent messages are not represented in the supplied dataset.
- **Deterministic Rule Validation:** The scripts validate schema, intent grouping, and action/abstention rules deterministically; they do not evaluate an external NLU/LLM classifier.
