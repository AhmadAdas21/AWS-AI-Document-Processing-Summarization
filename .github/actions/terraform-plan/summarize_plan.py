"""Summarise a Terraform plan (from `terraform show -json`) without its values.

Writes the list of changes to the job summary, prints it to the log, and sets
the step outputs `has-changes` and `changes-sha`. Only actions and addresses are
shown, because the values can be private and this repository's logs are public.

Usage: terraform show -json tfplan | python3 summarize_plan.py <environment>
"""

import hashlib
import json
import os
import sys
from collections import Counter

ORDER = ["create", "update", "replace", "delete"]


def label(actions: list[str]) -> str:
    if sorted(actions) == ["create", "delete"]:
        return "replace"
    return "+".join(actions)


def changes(plan: dict) -> list[tuple[str, str]]:
    found = []
    for change in plan.get("resource_changes") or []:
        actions = change["change"]["actions"]
        if actions not in (["no-op"], ["read"]):
            found.append((label(actions), change["address"]))
    for name, change in (plan.get("output_changes") or {}).items():
        if change["actions"] != ["no-op"]:
            found.append((label(change["actions"]), f"output.{name}"))
    return sorted(found, key=lambda item: (item[1], item[0]))


def summary(environment: str, items: list[tuple[str, str]]) -> str:
    lines = [f"### Terraform plan: {environment}", ""]
    if not items:
        return "\n".join([*lines, "No changes.", ""])

    counts = Counter(action for action, _ in items)
    ordered = sorted(counts, key=lambda a: (ORDER.index(a) if a in ORDER else len(ORDER), a))
    lines += ["**" + ", ".join(f"{counts[a]} to {a}" for a in ordered) + "**", ""]
    if counts["delete"] or counts["replace"]:
        lines += [
            "> [!WARNING]",
            "> Some resources will be deleted or replaced. Check that no data is lost.",
            "",
        ]
    lines += ["| Action | Address |", "|---|---|"]
    lines += [f"| {action} | `{address}` |" for action, address in items]
    return "\n".join([*lines, ""])


def append(path_variable: str, text: str) -> None:
    path = os.environ.get(path_variable)
    if path:
        with open(path, "a", encoding="utf-8") as handle:
            handle.write(text)


def main() -> int:
    environment = sys.argv[1] if len(sys.argv) > 1 else "unknown"
    items = changes(json.load(sys.stdin))
    listing = "".join(f"{action}\t{address}\n" for action, address in items)

    append("GITHUB_STEP_SUMMARY", summary(environment, items))
    append(
        "GITHUB_OUTPUT",
        f"has-changes={'true' if items else 'false'}\n"
        f"changes-sha={hashlib.sha256(listing.encode()).hexdigest()}\n",
    )
    print(f"{environment}: {len(items)} changes")
    print(listing, end="")
    return 0


if __name__ == "__main__":
    sys.exit(main())
