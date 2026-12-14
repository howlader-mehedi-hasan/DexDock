#!/usr/bin/env python3
import sys
import re

def check_allman(file_path):
    violations = []
    with open(file_path, "r", encoding="utf-8") as f:
        lines = f.readlines()

    for idx, line in enumerate(lines, start=1):
        # Strip string literals and comments to avoid false positives in quotes
        clean_line = re.sub(r'".*?"', '""', line)
        clean_line = re.sub(r'//.*', '', clean_line)

        # Check if '{' is present
        if '{' in clean_line:
            prefix = clean_line[:clean_line.index('{')]
            if prefix.strip() != '':
                violations.append((idx, line.strip()))

    return violations

if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: check_allman.py <file1> <file2> ...")
        sys.exit(1)

    total_violations = 0
    for path in sys.argv[1:]:
        v = check_allman(path)
        if v:
            print(f"Violations in {path}:")
            for line_no, content in v:
                print(f"  Line {line_no}: {content}")
            total_violations += len(v)
        else:
            print(f"✓ {path} strictly conforms to Allman style.")

    sys.exit(0 if total_violations == 0 else 1)

