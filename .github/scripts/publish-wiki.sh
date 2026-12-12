#!/bin/sh
# Usage: publish-wiki.sh <source dir> <wiki remote url> <commit message>
set -eu

source_dir=$1
remote=$2
message=$3

checkout=$(mktemp -d)
trap 'rm -rf "$checkout"' EXIT

git clone --quiet --depth 1 "$remote" "$checkout"

find "$checkout" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
cp "$source_dir"/*.md "$checkout"/

# Pages link to each other as Page.md so links resolve on disk; the wiki wants Page.
sed -i.bak -E 's/\]\(([A-Za-z0-9_-]+)\.md(#[^)]*)?\)/](\1\2)/g' "$checkout"/*.md
rm -f "$checkout"/*.bak

cd "$checkout"
git add --all
if git diff --cached --quiet; then
    echo "Wiki already up to date"
    exit 0
fi
git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
    commit --quiet -m "$message"
git push --quiet origin HEAD
echo "Wiki published"
