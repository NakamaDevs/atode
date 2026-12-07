#!/bin/sh
# Run the unittest suites of the Python scripts under scripts/.
set -eu
cd "$(git rev-parse --show-toplevel)"
PYTHONDONTWRITEBYTECODE=1 exec python -m unittest discover -s scripts -p 'test_*.py' -v
