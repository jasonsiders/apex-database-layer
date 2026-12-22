"""Runs sf code-analyzer, then writes a Markdown summary and GitHub Actions outputs from its violations."""

import argparse
import collections
import json
import subprocess
import sys
from pathlib import Path

#### --- GLOBAL ---- ####
# Enumerates icons to be displayed for each severity level
icons = {
    1: "⚫",
    2: "🔴",
    3: "🟠",
    4: "🟡",
    5: "⚪",
}
# Describes each severity level
severity_descriptions = {1: "Critical", 2: "High", 3: "Medium", 4: "Low", 5: "Info"}


#### --- HELPER ---- ####
def build_header(violations, threshold, num_above_threshold):
    """Builds the summary's header, which says whether the check passed.

    Args:
        violations: Every violation found.
        threshold: The most severe level allowed without failing.
        num_above_threshold: How many violations meet or exceed the threshold.

    Returns:
        The header's HTML lines.
    """
    title = (
        "<h3>✅ Static Analysis: Check Passed</h3>"
        if num_above_threshold == 0
        else "<h3>🚨 Static Analysis: Check Failed</h3>"
    )
    threshold_description = severity_descriptions.get(threshold)
    detail = (
        f"Analyzed changed files, and found {len(violations)} potential violations. "
        f"{num_above_threshold} meets or exceeds the set severity threshold: "
        f"<code>{threshold_description}</code><br/>"
    )
    return [title, detail]


def build_recap(severity_counts):
    """Builds a blockquoted recap of how many violations each severity level has.

    Args:
        severity_counts: The number of violations by severity level.

    Returns:
        The recap's HTML lines.
    """
    lines = ["<br/><blockquote>"]
    for severity, description in severity_descriptions.items():
        icon = icons.get(severity, ":white_circle:")
        num = severity_counts.get(severity, 0)
        lines.append(f"<b>{icon} {num} {description}</b> severity violation(s)<br/>")
    lines.append("</blockquote>")
    return lines


def build_table(violations):
    """Builds an HTML table with one row per violation, or nothing when there are none.

    Args:
        violations: Every violation found, most severe first.

    Returns:
        The table's HTML lines.
    """
    lines = []
    if violations:
        lines.append("<table><tr><th> </th><th>Location</th><th>Rule</th><th>Message</th></tr>")
        for v in violations:
            row = (
                f"<tr><td>{v.get('icon')}</td><td><sup>{v.get('location')}</sup></td>"
                f"<td><sup>{v.get('rule')}</sup></td><td><sup>{v.get('message')}</sup></td></tr>"
            )
            lines.append(row)
        lines.append("</table>")
    return lines


def define_args():
    """Defines the arguments the main program accepts.

    Returns:
        The parsed arguments.
    """
    parser = argparse.ArgumentParser(
        description="Run sf code-analyzer against a target directory"
    )
    parser.add_argument(
        "--results-file",
        help="Path that output variables will be saved to. This is a .txt file, for use in Github actions",
        default="results.txt",
    )
    parser.add_argument(
        "--sfca-output-file",
        help="Path that sf code analyzer's raw .json results will be saved to",
        default="sfca_results.json",
    )
    parser.add_argument(
        "--summary-file",
        help="Path that the formatted .md summary will be saved to",
        default="static_analysis_summary.md",
    )
    parser.add_argument("--target", help="The directory to scan", default="source/")
    parser.add_argument(
        "--threshold",
        help="Defines the severity threshold of violations that are allowed w/out failure",
        type=int,
        choices=[1, 2, 3, 4, 5],
        default=2,
    )
    return parser.parse_args()


def get_sfca_violation_location(violation):
    """Joins a violation's locations into one string for the table, since one violation may have several.

    Args:
        violation: A violation from sf code-analyzer's JSON output.

    Returns:
        The locations as path:line:column, one per line.
    """
    locations = []
    for l in violation.get("locations", []):
        # Note: Omit everything before the actual working directory:
        path = "source/" + l.get("file").split("source/", 1)[-1]
        start_line = l.get("startLine", "?")
        start_col = l.get("startColumn", "?")
        loc = f"{path}:{start_line}:{start_col}"
        locations.append(loc)
    return "\n".join(locations)


def run_sfca(target, output="sfca_results.json"):
    """Runs sf code-analyzer and reads its violations into the shape the summary uses.

    Args:
        target: The path to scan.
        output: Where sf code-analyzer writes its raw JSON results.

    Returns:
        The violations.
    """
    cmd = ["sf", "code-analyzer", "run", "--output-file", output, "--target", target]
    print("Running sf code-analyzer...\n", " ".join(cmd))
    # sf's own output goes to the job log, so a failure shows its reason
    subprocess.run(cmd, check=True)
    with open(output) as f:
        data = json.load(f)
    violations = []
    for v in data.get("violations", []):
        engine = v.get("engine")
        rule_name = v.get("rule")
        violation = {
            "icon": icons.get(v.get("severity"), ":white_circle:"),
            "location": get_sfca_violation_location(v),
            "message": v.get("message", ""),
            "rule": f"{engine}:{rule_name}",
            "severity": v.get("severity", 5),
        }
        violations.append(violation)
    print(f"{len(violations)} sf code-analyzer violations")
    return violations


def scan(args):
    """Runs the scanning tools and sorts their violations from most to least severe.

    Args:
        args: The parsed arguments.

    Returns:
        The sorted violations.
    """
    all_violations = run_sfca(args.target, output=args.sfca_output_file)
    all_violations.sort(key=lambda v: v.get("severity", 5))
    print(f"🐞 Violations: ", json.dumps(all_violations))
    return all_violations


def set_gh_outputs(results_file, severity_counts, num_above_threshold):
    """Writes the outputs that later GitHub Actions steps read.

    Args:
        results_file: Where to write the outputs.
        severity_counts: The number of violations by severity level.
        num_above_threshold: How many violations meet or exceed the threshold.
    """
    outputs = [
        f"num-violations-above-threshold={num_above_threshold}",
        f"num-critical-severity-violations={severity_counts.get(1, 0)}",
        f"num-high-severity-violations={severity_counts.get(2, 0)}",
        f"num-medium-severity-violations={severity_counts.get(3, 0)}",
        f"num-low-severity-violations={severity_counts.get(4, 0)}",
        f"num-info-severity-violations={severity_counts.get(5, 0)}",
    ]
    Path(results_file).write_text("\n".join(outputs))


def summarize(violations, args):
    """Writes the Markdown summary and the GitHub Actions outputs for the violations.

    Args:
        violations: Every violation found, most severe first.
        args: The parsed arguments.
    """
    severity_counts = collections.Counter(v.get("severity", 5) for v in violations)
    num_above_threshold = sum(1 for v in violations if v.get("severity", 5) <= args.threshold)
    header_lines = build_header(violations, args.threshold, num_above_threshold)
    recap_lines = build_recap(severity_counts)
    table_lines = build_table(violations)
    summary = "\n".join(header_lines + recap_lines + table_lines)
    Path(args.summary_file).write_text(summary)
    set_gh_outputs(args.results_file, severity_counts, num_above_threshold)


#### ---- MAIN ---- ####
if __name__ == "__main__":
    try:
        args = define_args()
        violations = scan(args)
        summarize(violations, args)
    except Exception as e:
        print("Error:", str(e), file=sys.stderr)
        sys.exit(1)
