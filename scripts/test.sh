#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# The Command Line Tools do not ship XCTest, so checks run as an executable.
exec swift run OpenCodeGoBarSelfTest "$@"
