"""Runs sf code-analyzer, then writes a Markdown summary and GitHub Actions outputs from its violations."""

import argparse
import collections
import json
import os
import subprocess
import sys
from pathlib import Path

#### --- GLOBAL ---- ####
# The icon for each of sf code-analyzer's severity levels, from 1, the most severe, to 5
ICONS = {
    1: "⚫",
    2: "🔴",
    3: "🟠",
    4: "🟡",
    5: "⚪",
}
# The name the summary gives each severity level
SEVERITY_DESCRIPTIONS = {1: "Critical", 2: "High", 3: "Medium", 4: "Low", 5: "Info"}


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
    threshold_description = SEVERITY_DESCRIPTIONS.get(threshold)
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
    recap_lines = [
        build_recap_line(severity, description, severity_counts)
        for severity, description in SEVERITY_DESCRIPTIONS.items()
    ]
    return ["<br/><blockquote>", *recap_lines, "</blockquote>"]


def build_recap_line(severity, description, severity_counts):
    """Builds the recap's line for one severity level.

    Args:
        severity: The severity level.
        description: The severity level's name.
        severity_counts: The number of violations by severity level.

    Returns:
        The line's HTML.
    """
    icon = ICONS.get(severity, ":white_circle:")
    count = severity_counts.get(severity, 0)
    return f"<b>{icon} {count} {description}</b> severity violation(s)<br/>"


def build_table(violations):
    """Builds an HTML table with one row per violation, or nothing when there are none.

    Args:
        violations: Every violation found, most severe first.

    Returns:
        The table's HTML lines.
    """
    if violations:
        rows = [build_row(violation) for violation in violations]
        return ["<table><tr><th> </th><th>Location</th><th>Rule</th><th>Message</th></tr>", *rows, "</table>"]
    else:
        return []


def build_row(violation):
    """Builds the table row for one violation.

    Args:
        violation: A violation, in the shape the summary uses.

    Returns:
        The row's HTML.
    """
    return (
        f"<tr><td>{violation.get('icon')}</td><td><sup>{violation.get('location')}</sup></td>"
        f"<td><sup>{violation.get('rule')}</sup></td><td><sup>{violation.get('message')}</sup></td></tr>"
    )


def parse_arguments():
    """Defines the arguments the main program accepts, then parses them.

    Returns:
        The parsed arguments.
    """
    parser = argparse.ArgumentParser(
        description="Run sf code-analyzer against the given files and directories"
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
    parser.add_argument(
        "--target",
        action="append",
        dest="targets",
        help="A file or directory to scan; repeat it to scan several",
        required=True,
    )
    parser.add_argument(
        "--threshold",
        help="Defines the severity threshold of violations that are allowed w/out failure",
        type=int,
        choices=[1, 2, 3, 4, 5],
        default=2,
    )
    return parser.parse_args()


def join_locations(violation):
    """Joins a violation's locations into one string for the table, since one violation may have several.

    Args:
        violation: A violation from sf code-analyzer's JSON output.

    Returns:
        The locations as path:line:column, one per line.
    """
    locations = [format_location(location) for location in violation.get("locations", [])]
    return "\n".join(locations)


def format_location(location):
    """Formats one of a violation's locations for the table.

    Args:
        location: A location from sf code-analyzer's JSON output.

    Returns:
        The location as path:line:column, with the path relative to the working directory, ex: the repo root.
    """
    file_path = location.get("file")
    path = os.path.relpath(file_path)
    start_line = location.get("startLine", "?")
    start_column = location.get("startColumn", "?")
    return f"{path}:{start_line}:{start_column}"


def collect_violations(targets, output="sfca_results.json"):
    """Runs sf code-analyzer and reads its violations into the shape the summary uses.

    Args:
        targets: The files and directories to scan.
        output: Where sf code-analyzer writes its raw JSON results.

    Returns:
        The violations.
    """
    run_code_analyzer(targets, output)
    raw_violations = read_raw_violations(output)
    violations = [to_violation(raw_violation) for raw_violation in raw_violations]
    print(f"{len(violations)} sf code-analyzer violations")
    return violations


def run_code_analyzer(targets, output):
    """Runs sf code-analyzer, which writes its raw JSON results to a file.

    Args:
        targets: The files and directories to scan.
        output: Where sf code-analyzer writes its raw JSON results.
    """
    target_arguments = []
    for target in targets:
        target_arguments.extend(["--target", target])
    command = ["sf", "code-analyzer", "run", "--output-file", output, *target_arguments]
    command_text = " ".join(command)
    print("Running sf code-analyzer...\n", command_text)
    # sf's own output goes to the job log, so a failure shows its reason
    subprocess.run(command, check=True)


def read_raw_violations(output):
    """Reads the violations sf code-analyzer wrote.

    Args:
        output: Where sf code-analyzer wrote its raw JSON results.

    Returns:
        The violations, as sf code-analyzer reports them.
    """
    with open(output) as results_file:
        results = json.load(results_file)
    return results.get("violations", [])


def to_violation(raw_violation):
    """Converts one of sf code-analyzer's violations into the shape the summary uses.

    Args:
        raw_violation: A violation from sf code-analyzer's JSON output.

    Returns:
        The violation's icon, location, message, rule, and severity.
    """
    engine = raw_violation.get("engine")
    rule_name = raw_violation.get("rule")
    # Unlike the severity, the icon has no default level, so a violation without one gets the fallback icon
    raw_severity = raw_violation.get("severity")
    return {
        "icon": ICONS.get(raw_severity, ":white_circle:"),
        "location": join_locations(raw_violation),
        "message": raw_violation.get("message", ""),
        "rule": f"{engine}:{rule_name}",
        "severity": raw_violation.get("severity", 5),
    }


def scan(arguments):
    """Runs the scanning tools and sorts their violations from most to least severe.

    Args:
        arguments: The parsed arguments.

    Returns:
        The sorted violations.
    """
    all_violations = collect_violations(arguments.targets, output=arguments.sfca_output_file)
    all_violations.sort(key=lambda violation: violation.get("severity", 5))
    violations_json = json.dumps(all_violations)
    print("🐞 Violations: ", violations_json)
    return all_violations


def write_github_outputs(results_file, severity_counts, num_above_threshold):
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
    outputs_text = "\n".join(outputs)
    Path(results_file).write_text(outputs_text)


def build_summary(violations, threshold, severity_counts, num_above_threshold):
    """Builds the Markdown summary: a header, a recap by severity level, and a table of the violations.

    Args:
        violations: Every violation found, most severe first.
        threshold: The most severe level allowed without failing.
        severity_counts: The number of violations by severity level.
        num_above_threshold: How many violations meet or exceed the threshold.

    Returns:
        The summary.
    """
    header_lines = build_header(violations, threshold, num_above_threshold)
    recap_lines = build_recap(severity_counts)
    table_lines = build_table(violations)
    return "\n".join(header_lines + recap_lines + table_lines)


def summarize(violations, arguments):
    """Writes the Markdown summary and the GitHub Actions outputs for the violations.

    Args:
        violations: Every violation found, most severe first.
        arguments: The parsed arguments.
    """
    severity_counts = collections.Counter(violation.get("severity", 5) for violation in violations)
    num_above_threshold = sum(1 for violation in violations if violation.get("severity", 5) <= arguments.threshold)
    summary = build_summary(violations, arguments.threshold, severity_counts, num_above_threshold)
    Path(arguments.summary_file).write_text(summary)
    write_github_outputs(arguments.results_file, severity_counts, num_above_threshold)


#### ---- MAIN ---- ####
if __name__ == "__main__":
    try:
        arguments = parse_arguments()
        violations = scan(arguments)
        summarize(violations, arguments)
    except Exception as error:
        message = str(error)
        print("Error:", message, file=sys.stderr)
        sys.exit(1)
