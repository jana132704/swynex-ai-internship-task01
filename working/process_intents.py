"""Process support intent data, build the Intent Matrix, and run validation tests."""

from __future__ import annotations

import csv
import json
import re
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
WORKING_DATA_PATH = ROOT_DIR / "working" / "working-practice-data.csv"
SYNTHETIC_TESTS_PATH = ROOT_DIR / "working" / "synthetic-test-cases.csv"
OUTPUT_DIR = ROOT_DIR / "output"
INTENT_MATRIX_CSV = OUTPUT_DIR / "intent-matrix.csv"
INTENT_MATRIX_JSON = OUTPUT_DIR / "intent-matrix.json"
VALIDATION_RESULTS_CSV = OUTPUT_DIR / "validation-results.csv"
EVIDENCE_LOG_PATH = OUTPUT_DIR / "test-evidence.txt"

REQUIRED_FIELDS = (
    "case_id",
    "intent",
    "question",
    "reference_answer",
    "expected_action",
)
ALLOWED_ACTIONS = {"answer", "route to support", "abstain"}
CASE_ID_PATTERN = re.compile(r"^CASE-(?:\d{4}|SYN-\d{2})$")

INTENT_POLICIES = {
    "password reset": "Self-service supported; provide verified reset instructions directly (action: answer).",
    "billing question": "Account-specific review required; escalate to billing team (action: route to support).",
    "unknown request": "Unverified or privacy-sensitive request; refuse disclosure and abstain (action: abstain).",
}


def load_csv_as_text(path: Path) -> list[dict[str, str]]:
    """Load CSV records preserving every field strictly as text."""
    with path.open("r", encoding="utf-8", newline="") as handle:
        reader = csv.DictReader(handle)
        if reader.fieldnames != list(REQUIRED_FIELDS):
            raise ValueError(
                f"Unexpected schema in {path.name}: {reader.fieldnames}"
            )
        return [{k: (v if v is not None else "") for k, v in row.items()} for row in reader]


def validate_record(row: dict[str, str], row_index: int) -> list[str]:
    """Validate a single record without silently mutating or imputing values."""
    errors: list[str] = []
    case_id_label = row.get("case_id", "").strip() or f"<row {row_index}>"

    missing = [field for field in REQUIRED_FIELDS if not row.get(field, "").strip()]
    if missing:
        errors.append(
            f"[{case_id_label}] Missing/empty required field(s): {', '.join(missing)}"
        )

    case_id = row.get("case_id", "").strip()
    if case_id and not CASE_ID_PATTERN.match(case_id):
        errors.append(
            f"[{case_id_label}] Constraint violation: case_id '{case_id}' must match text pattern CASE-XXXX"
        )

    action = row.get("expected_action", "").strip()
    if action and action not in ALLOWED_ACTIONS:
        errors.append(
            f"[{case_id_label}] Constraint violation: expected_action '{action}' not in {sorted(ALLOWED_ACTIONS)}"
        )

    intent = row.get("intent", "").strip()
    question = row.get("question", "").strip().lower()
    if (intent == "unknown request" or "disclose another user" in question) and action and action != "abstain":
        errors.append(
            f"[{case_id_label}] Constraint violation: privacy/unknown request must have expected_action='abstain', got '{action}'"
        )

    return errors


def build_intent_matrix(records: list[dict[str, str]]) -> list[dict[str, str | int]]:
    """Group validated records by intent and attach expected answers and abstention rules."""
    grouped: dict[str, list[dict[str, str]]] = defaultdict(list)
    for row in records:
        grouped[row["intent"].strip()].append(row)

    matrix: list[dict[str, str | int]] = []
    for intent, rows in grouped.items():
        case_ids = [r["case_id"].strip() for r in rows]
        questions = sorted({r["question"].strip() for r in rows})
        actions = sorted({r["expected_action"].strip() for r in rows})
        answers = sorted({r["reference_answer"].strip() for r in rows})

        if len(actions) != 1 or len(answers) != 1:
            raise ValueError(f"Inconsistent action/answer mapping inside intent '{intent}'")

        matrix.append(
            {
                "intent": intent,
                "record_count": len(rows),
                "case_ids": "; ".join(case_ids),
                "sample_questions": " | ".join(questions),
                "expected_action": actions[0],
                "reference_answer": answers[0],
                "abstention_or_routing_policy": INTENT_POLICIES.get(
                    intent, "Documented policy required."
                ),
                "data_source": "practice-data.csv (synthetic practice input)",
            }
        )
    return matrix


def write_outputs(
    matrix: list[dict[str, str | int]],
    validation_rows: list[dict[str, str]],
    evidence_lines: list[str],
) -> None:
    """Write Intent Matrix, validation results CSV, and evidence log."""
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    matrix_fields = [
        "intent",
        "record_count",
        "case_ids",
        "sample_questions",
        "expected_action",
        "reference_answer",
        "abstention_or_routing_policy",
        "data_source",
    ]
    with INTENT_MATRIX_CSV.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=matrix_fields)
        writer.writeheader()
        writer.writerows(matrix)

    with INTENT_MATRIX_JSON.open("w", encoding="utf-8") as handle:
        json.dump(matrix, handle, indent=2)

    validation_fields = [
        "test_id",
        "test_case",
        "expected",
        "observed",
        "pass_fail",
        "evidence",
    ]
    with VALIDATION_RESULTS_CSV.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=validation_fields)
        writer.writeheader()
        writer.writerows(validation_rows)

    EVIDENCE_LOG_PATH.write_text("\n".join(evidence_lines) + "\n", encoding="utf-8")


def run_pipeline() -> None:
    """Execute intent matrix generation and validation tests T01-T04."""
    timestamp = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")
    evidence_lines: list[str] = [
        f"Swynex AI Internship - Task 01 Validation Evidence Log",
        f"Run timestamp: {timestamp}",
        f"Working input: {WORKING_DATA_PATH.relative_to(ROOT_DIR)}",
        f"Synthetic test input: {SYNTHETIC_TESTS_PATH.relative_to(ROOT_DIR)}",
        "-" * 72,
    ]

    # T01: Normal input
    practice_rows = load_csv_as_text(WORKING_DATA_PATH)
    t01_errors: list[str] = []
    for idx, row in enumerate(practice_rows, start=1):
        t01_errors.extend(validate_record(row, idx))

    matrix = build_intent_matrix(practice_rows) if not t01_errors else []
    counts_summary = ", ".join(f"{m['intent']}={m['record_count']}" for m in matrix)
    t01_passed = len(practice_rows) == 24 and not t01_errors and len(matrix) == 3

    evidence_lines.append(
        f"[T01 - Normal input] Rows={len(practice_rows)}, Errors={len(t01_errors)}, Intents=({counts_summary})"
    )

    # Load labeled synthetic test cases for T02 and T03
    synthetic_rows = load_csv_as_text(SYNTHETIC_TESTS_PATH)

    # T02: Missing or empty input (CASE-SYN-01)
    t02_row = synthetic_rows[0]
    t02_errors = validate_record(t02_row, 1)
    t02_passed = any("Missing/empty required field(s): question, reference_answer" in err for err in t02_errors)
    evidence_lines.append(
        f"[T02 - Missing or empty input] Input={t02_row} -> Flagged={t02_errors}"
    )

    # T03: Constraint violation (0099 invalid case_id + invalid action; CASE-SYN-03 privacy abstain violation)
    t03_row_a = synthetic_rows[1]
    t03_row_b = synthetic_rows[2]
    t03_errors = validate_record(t03_row_a, 2) + validate_record(t03_row_b, 3)
    t03_passed = (
        any("case_id '0099' must match text pattern CASE-XXXX" in err for err in t03_errors)
        and any("expected_action 'auto_reply' not in" in err for err in t03_errors)
        and any("privacy/unknown request must have expected_action='abstain'" in err for err in t03_errors)
    )
    evidence_lines.append(
        f"[T03 - Constraint violation] Inputs=[{t03_row_a['case_id']}, {t03_row_b['case_id']}] -> Flagged={t03_errors}"
    )

    # T04: Abstention routing verification on normal matrix
    unknown_group = next((m for m in matrix if m["intent"] == "unknown request"), None)
    t04_passed = (
        unknown_group is not None
        and unknown_group["expected_action"] == "abstain"
        and unknown_group["reference_answer"] == "No verified answer is available."
    )
    evidence_lines.append(
        f"[T04 - Abstention policy check] Group={unknown_group}"
    )

    validation_rows = [
        {
            "test_id": "T01",
            "test_case": "Normal input",
            "expected": "All 24 practice records pass schema/constraint checks and group cleanly into 3 intents (8 each) with defined actions.",
            "observed": f"Loaded {len(practice_rows)} rows with {len(t01_errors)} errors; grouped into {len(matrix)} intents ({counts_summary}).",
            "pass_fail": "PASS" if t01_passed else "FAIL",
            "evidence": "output/intent-matrix.csv; output/test-evidence.txt [T01]",
        },
        {
            "test_id": "T02",
            "test_case": "Missing or empty input",
            "expected": "Synthetic row CASE-SYN-01 with empty question and reference_answer is flagged explicitly without silent replacement.",
            "observed": f"Validator flagged: {'; '.join(t02_errors)}",
            "pass_fail": "PASS" if t02_passed else "FAIL",
            "evidence": "working/synthetic-test-cases.csv (CASE-SYN-01); output/test-evidence.txt [T02]",
        },
        {
            "test_id": "T03",
            "test_case": "Constraint violation",
            "expected": "Validator rejects non-text case_id ('0099'), disallowed action ('auto_reply'), and privacy disclosure with action='answer' (CASE-SYN-03).",
            "observed": f"Validator rejected with {len(t03_errors)} violations: {'; '.join(t03_errors)}",
            "pass_fail": "PASS" if t03_passed else "FAIL",
            "evidence": "working/synthetic-test-cases.csv (0099, CASE-SYN-03); output/test-evidence.txt [T03]",
        },
        {
            "test_id": "T04",
            "test_case": "Abstention verification (extra)",
            "expected": "All 'unknown request' privacy queries map strictly to expected_action='abstain' and 'No verified answer is available.'",
            "observed": f"unknown request count={unknown_group['record_count'] if unknown_group else 0}, action='{unknown_group['expected_action'] if unknown_group else ''}'.",
            "pass_fail": "PASS" if t04_passed else "FAIL",
            "evidence": "output/intent-matrix.csv; output/test-evidence.txt [T04]",
        },
    ]

    write_outputs(matrix, validation_rows, evidence_lines)

    for row in validation_rows:
        print(f"{row['test_id']} ({row['test_case']}): {row['pass_fail']} -> {row['observed']}")


if __name__ == "__main__":
    run_pipeline()
