#!/usr/bin/env python3
"""Turns compiler, test and lint findings in a log into GitHub annotations.

    scripts/ci-annotate.py LOG TITLE [DIFF]

Every finding becomes one line of a single error annotation, so the whole list
shows on the run page and in the check run, without downloading the log.
"""

import re
import sys

PATTERNS = [
    re.compile(r"^(?P<path>/?[^\s:][^:]*\.swift):(?P<line>\d+):(?P<col>\d+): (?P<kind>error|warning): (?P<text>.*)$"),
    re.compile(r".*(recorded an issue|✘ Test|Test .* failed|\*\* TEST FAILED|\*\* BUILD FAILED).*"),
    re.compile(r"^(error|xcodebuild: error): .*"),
]


def escape(text):
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def main():
    log_path, title = sys.argv[1], sys.argv[2]
    diff_path = sys.argv[3] if len(sys.argv) > 3 else ""
    findings = []
    with open(log_path, encoding="utf-8", errors="replace") as log:
        for raw_line in log:
            line = raw_line.rstrip("\n")
            line = re.sub(r"^.*/MyNextMovie(Tests)?/", lambda m: m.group(0).split("/")[-2] + "/", line)
            if any(pattern.match(line) for pattern in PATTERNS) and line not in findings:
                findings.append(line)
    report = findings[:300]
    if diff_path:
        with open(diff_path, encoding="utf-8", errors="replace") as diff:
            diff_text = diff.read()
        if diff_text.strip():
            report.append("---- swift-format diff ----")
            report.extend(diff_text.splitlines()[:1500])
    if report:
        print(f"::error title={title}::" + escape("\n".join(report)))
    else:
        print(f"::notice title={title}::nothing found")


main()
