#!/bin/bash
# Publishes site/ (the away-from-home widget page) to the gh-pages branch,
# which GitHub Pages serves. It holds no readings and no keys.
set -euo pipefail
cd "$(dirname "$0")/.."
site="$PWD/site"
remote="$(git remote get-url origin)"
name="$(git config user.name)"; email="$(git config user.email)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
git clone -q --depth 1 --branch gh-pages "$remote" "$work/pages"
cd "$work/pages"
git rm -rqf . >/dev/null
cp -R "$site"/. .
git add -A
if git diff --cached --quiet; then echo "Already up to date."; exit 0; fi
git -c user.name="$name" -c user.email="$email" commit -qm "site: publish widget page"
git push -q origin gh-pages
echo "Published."
