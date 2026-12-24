# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""Judge a report of Autobahn.

    uv run --script autobahn.py REPORT/index.json 'CASES'

CASES is what Autobahn was asked to run, such as '1.* 12.3.*'. Every one of them has to be
there, and to have passed. There is no other way to pass than OK, but for those below.
"""

import json
import sys
from collections import Counter
from fnmatch import fnmatchcase

# Version 25.10.1 has 517 cases.
GROUPS = {"1": 16, "2": 11, "3": 7, "4": 10, "5": 20, "6": 145, "7": 37, "9": 54, "10": 1}
GROUPS |= {f"12.{n}": 18 for n in range(1, 6)} | {f"13.{n}": 18 for n in range(1, 8)}

# The RFC leaves open what happens in these, so that Autobahn has no judgement on them.
CLOSE = (
    "RFC 6455, 1.4: After sending a control frame indicating the connection should be closed, "
    "a peer does not send any further data"
)
CODES = (
    "RFC 6455, 5.5.1: the first two bytes of the body MUST be a 2-byte unsigned integer (in network byte order) "
    "representing a status code with value /code/ defined in Section 7.4. (It defines none above 4999.)"
)
INFORMATIONAL = {"7.1.6": CLOSE, "7.13.1": CODES, "7.13.2": CODES}

# In these a good message and a fault come in one piece. Whoever has received the message
# can be too late with the answer, because the connection has failed by then.
FAULT = (
    "RFC 6455, 7.1.7: An endpoint MUST NOT continue to attempt to process data (including a responding "
    "Close frame) from the remote endpoint after being instructed to _Fail the WebSocket Connection_."
)
NON_STRICT = {case: FAULT for case in "3.2 3.3 3.4 4.1.3 4.1.4 4.1.5 4.2.3 4.2.4 4.2.5 5.15".split()}


def check_count(cases, patterns):
    """Stop when a case is missing that was asked for."""
    chosen = {name for name in GROUPS if any(fnmatchcase(f"{name}.", pattern) for pattern in patterns)}
    others = set()
    for pattern in patterns:
        if any(fnmatchcase(f"{name}.", pattern) for name in GROUPS):
            continue
        # A single case, or a part of a group, whose size is not known here.
        found = {case for case in cases if fnmatchcase(case, pattern)}
        if not found:
            sys.exit(f"There is no case {pattern}")
        others |= {case for case in found if not any(case.startswith(f"{name}.") for name in chosen)}
    expected = sum(GROUPS[name] for name in chosen) + len(others)
    if len(cases) != expected:
        sys.exit(f"There should be {expected} cases")


def main(path, patterns):
    with open(path) as file:
        ((agent, cases),) = json.load(file).items()
    failures = []
    counts = Counter()
    for case in sorted(cases, key=lambda name: [int(part) for part in name.split(".")]):
        behavior, closing = cases[case]["behavior"], cases[case]["behaviorClose"]
        counts[behavior] += 1
        if (behavior, closing) == ("OK", "OK"):
            continue
        reason = None
        if behavior == closing == "INFORMATIONAL":
            reason = INFORMATIONAL.get(case)
        elif (behavior, closing) == ("NON-STRICT", "OK"):
            reason = NON_STRICT.get(case)
        print(f"{case}: {behavior}, closing {closing}. {reason or 'WRONG'}")
        if not reason:
            failures.append(case)
    print(f"{agent}, {' '.join(patterns)}: {len(cases)} cases, {', '.join(f'{count} {name}' for name, count in counts.items())}")
    check_count(cases, patterns)
    if failures:
        sys.exit(f"{len(failures)} did not pass: {' '.join(failures)}")


main(sys.argv[1], sys.argv[2].split())
