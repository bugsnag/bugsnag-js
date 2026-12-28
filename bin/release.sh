#!/usr/bin/env bash

set -euxo pipefail

error_missing_field () {
  echo "Missing required env var: $1"
  exit 1
}

# Ensure all required variables are set before doing any work
if [[ -z ${GITHUB_USER:-} ]]; then error_missing_field "GITHUB_USER"; fi
if [[ -z ${GITHUB_ACCESS_TOKEN:-} ]]; then error_missing_field "GITHUB_ACCESS_TOKEN"; fi
if [[ -z ${RELEASE_BRANCH:-} ]]; then error_missing_field "RELEASE_BRANCH"; fi
if [[ -z ${VERSION:-} ]]; then error_missing_field "VERSION"; fi
if [[ -z ${DIST_TAG:-} ]]; then error_missing_field "DIST_TAG"; fi
if [[ -z ${AWS_ACCESS_KEY_ID:-} ]]; then error_missing_field "AWS_ACCESS_KEY_ID"; fi
if [[ -z ${AWS_SECRET_ACCESS_KEY:-} ]]; then error_missing_field "AWS_SECRET_ACCESS_KEY"; fi
if [[ -z ${AWS_SESSION_TOKEN:-} ]]; then error_missing_field "AWS_SESSION_TOKEN"; fi

git clone --single-branch --recursive \
  --branch "$RELEASE_BRANCH" \
  https://"$GITHUB_USER":"$GITHUB_ACCESS_TOKEN"@github.com/bugsnag/bugsnag-js.git

cd /app/bugsnag-js

# "ci" rather than "install" ensures the process doesn't make the work tree dirty by modifying lockfiles
npm ci

# check if CDN packages changed – if they didn't we don't need to upload to the CDN
BROWSER_PACKAGE_CHANGED=$(npx lerna changed --parseable | grep -c packages/browser$ || test $? = 1;)
WORKER_PACKAGE_CHANGED=$(npx lerna changed --parseable | grep -c packages/web-worker$ || test $? = 1;)

# increment package version numbers
if [ -z "${RETRY_PUBLISH:-}" ]; then
  # ensure we don't use legacy peer deps when bumping versions (https://github.com/nrwl/nx/issues/22066)
  # bump versions but don't commit or tag yet, so the lockfile can be regenerated first
  npm_config_legacy_peer_deps=false npx lerna version "$VERSION" --no-push --no-git-tag-version --yes

  # lerna regenerates package-lock.json while the node_modules created by "npm ci" is present, which makes
  # npm prune packages that are only reached through peer dependencies. The resulting lockfile is rejected
  # by "npm ci" (e.g. "Missing: @types/node@x.y.z from lock file"), so regenerate it with node_modules
  # moved aside to keep it complete.
  mv node_modules ../node_modules.release-hold
  git checkout -- package-lock.json
  npm_config_legacy_peer_deps=false npm install --package-lock-only --ignore-scripts
  mv ../node_modules.release-hold node_modules

  # fail before anything is committed or pushed if the lockfile cannot be installed
  npm ci --dry-run --ignore-scripts

  NEW_VERSION=$(node -p "require('./lerna.json').version")
  git add -u
  git commit -m "v$NEW_VERSION"
  git tag -a "v$NEW_VERSION" -m "v$NEW_VERSION"
fi

# build packages
npx lerna run build

# push local changes and tags
git push origin --follow-tags

# publish
if [ -v RETRY_PUBLISH ]; then
  npx lerna publish from-package --dist-tag "$DIST_TAG"
else
  npx lerna publish from-git --dist-tag "$DIST_TAG"
fi

if [ "$BROWSER_PACKAGE_CHANGED" -eq 1 ] || [  -v FORCE_CDN_UPLOAD ]; then
  npx lerna run cdn-upload --scope @bugsnag/browser
fi

if [ "$WORKER_PACKAGE_CHANGED" -eq 1 ] || [  -v FORCE_CDN_UPLOAD ]; then
  npx lerna run cdn-upload --scope @bugsnag/web-worker
fi
