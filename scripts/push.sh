#!/bin/bash
# Sends the app to its build repository (founden-bot/glpcompare-ios, public: no key, partner term or payout goes in it), whose Mac builds it.
# $1: the commit's words. Then: scripts/results.sh reads what came out.
set -e
cd "$(dirname "$0")/.."
REPO="${TMPDIR:-/tmp}/glpcompare-ios"
URL="$FOUNDEN_BACKEND_URL/enterprise/companies/$FOUNDEN_COMPANY_ID/github/git/founden-bot/glpcompare-ios.git"
mkdir -p "$REPO"
[ -d "$REPO/.git" ] || git -C "$REPO" init -q -b main
rsync -a --delete --exclude .git --exclude build --exclude store --exclude "*.xcodeproj" --exclude Info.plist --exclude .DS_Store ./ "$REPO/"
printf 'build/\n*.xcodeproj\nInfo.plist\n.DS_Store\n' > "$REPO/.gitignore"
cd "$REPO"
git add -A
git -c user.name="founden-bot" -c user.email="founden-bot@users.noreply.github.com" commit -qm "${1:-Update the app}

Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>" || true
git -c http.postBuffer=157286400 -c http.extraHeader="Authorization: Bearer $FOUNDEN_API_TOKEN" push -qf "$URL" main
git log --oneline | head -1
