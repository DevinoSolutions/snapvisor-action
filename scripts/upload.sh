#!/usr/bin/env bash
# Runs the Snapvisor CLI `upload` command for the composite action in action.yml.
#
# Inputs arrive as INPUT_* environment variables (never interpolated into this
# script). ACTION_PATH is the root of this action's checkout.
set -euo pipefail

ACTION_PATH="${GITHUB_ACTION_PATH:?GITHUB_ACTION_PATH is not set}"

if [ -z "${INPUT_DIRECTORY:-}" ]; then
  echo "::error::'directory' input is required." >&2
  exit 1
fi

cli_version="${INPUT_CLI_VERSION:-}"
if [ -z "${cli_version}" ]; then
  cli_version="$(node -p "require(process.argv[1]).dependencies['@snapvisor/cli']" "${ACTION_PATH}/cli/package.json")"
fi

# Trailing blanks and line breaks (for example from a YAML block scalar) are not part of the version.
while [[ "${cli_version}" == *[[:space:]] ]]; do cli_version="${cli_version%?}"; done

# `cli-version` is always appended to the package name below, so it must be a
# plain version, range or dist-tag. A value with ":" or "/" could otherwise turn
# the spec into a git, file or URL source. The whole value must match: bash anchors
# `^` and `$` to the whole string, so a value with a line break cannot pass because
# one of its lines looks right.
version_re='^[0-9A-Za-z._+^~*<>=-]+$'
exact_re='^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.+-]+)?$'
if [[ ! "${cli_version}" =~ ${version_re} ]]; then
  echo "::error::'cli-version' must be an npm version, version range or dist-tag (letters, digits and . _ + ^ ~ * < > = - only)." >&2
  exit 1
fi

bundled_version="$(node -p "require(process.argv[1]).dependencies['@snapvisor/cli']" "${ACTION_PATH}/cli/package.json")"

if [[ ! "${cli_version}" =~ ${exact_re} ]]; then
  echo "::warning::cli-version '${cli_version}' is not an exact version, so the CLI that runs can change between builds. Use an exact version such as ${bundled_version}." >&2
fi

flags=()
[ -n "${INPUT_BUILD_NAME:-}" ]       && flags+=(--build-name "${INPUT_BUILD_NAME}")
[ "${INPUT_PARALLEL:-}" = "true" ]   && flags+=(--parallel)
[ -n "${INPUT_PARALLEL_TOTAL:-}" ]   && flags+=(--parallel-total "${INPUT_PARALLEL_TOTAL}")
[ -n "${INPUT_PARALLEL_NONCE:-}" ]   && flags+=(--parallel-nonce "${INPUT_PARALLEL_NONCE}")
[ -n "${INPUT_REFERENCE_BRANCH:-}" ] && flags+=(--reference-branch "${INPUT_REFERENCE_BRANCH}")

# Install the CLI into its own directory outside the caller's workspace. npm
# looks for a project .npmrc from its working directory, and the CLI is started
# by absolute path below, so neither a .npmrc nor a node_modules/.bin in the
# caller's repository can change which CLI runs. Install scripts are skipped:
# the dependency tree has none, and the upload does not need any.
cli_dir="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/snapvisor-cli.XXXXXX")"
if [ "${cli_version}" = "${bundled_version}" ]; then
  # The version this action release was tested with: install from its lockfile.
  cp "${ACTION_PATH}/cli/package.json" "${ACTION_PATH}/cli/package-lock.json" "${cli_dir}/"
  (cd "${cli_dir}" && npm ci --ignore-scripts --no-audit --no-fund)
else
  printf '{"private":true}\n' > "${cli_dir}/package.json"
  (cd "${cli_dir}" && npm install --ignore-scripts --no-audit --no-fund "@snapvisor/cli@${cli_version}")
fi

log="$(mktemp)"
echo "Running: snapvisor-cli@${cli_version} upload ${flags[*]:-} -- \"${INPUT_DIRECTORY}\""

# The CLI prints "Build created: <url>" to stderr via its spinner; capture both
# streams. "--" keeps a directory value that starts with "-" from being read as
# an option.
"${cli_dir}/node_modules/.bin/snapvisor" upload ${flags[@]+"${flags[@]}"} -- "${INPUT_DIRECTORY}" 2>&1 | tee "${log}"

# Only URL-safe characters are accepted so the value is safe to pass on to later
# steps.
build_url="$(grep -oE 'https?://[A-Za-z0-9._~:/%-]+/builds/[0-9]+' "${log}" | head -n1 || true)"
echo "build-url=${build_url}" >> "${GITHUB_OUTPUT}"

if [ -n "${build_url}" ]; then
  echo "Snapvisor build: ${build_url}"
  {
    echo "### Snapvisor"
    echo "Build: ${build_url}"
  } >> "${GITHUB_STEP_SUMMARY}"
else
  echo "::warning::Could not parse a build URL from the Snapvisor CLI output." >&2
fi
