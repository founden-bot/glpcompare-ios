#!/bin/bash
# Reads what the Mac built last into $1 (a folder; $2 the branch, "results-macos-15-intel" say), and says for which commit. The repository is
# public, so it is read from GitHub itself.
rm -rf "$1"; git clone -q --depth 1 -b "${2:-results}" https://github.com/founden-bot/glpcompare-ios.git "$1" 2>/dev/null || { echo "no results yet"; exit 1; }
cat "$1/commit.txt"; cat "$1/steps.log" 2>/dev/null; [ -s "$1/errors.txt" ] && cat "$1/errors.txt"; true
