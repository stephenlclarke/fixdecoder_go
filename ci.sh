#!/usr/bin/env bash

# SPDX-License-Identifier: AGPL-3.0-only
# SPDX-FileCopyrightText: 2026 Steve Clarke <stephenlclarke@mac.com> - https://xyzzy.tools
#
# fixdecoder command-line entry point and CLI orchestration.
#
# The binary ties together the dictionary tooling and the streaming FIX log
# prettifier.  This file is intentionally light on protocol logic; it wires
# user input into the focused modules under `src/decoder` and `src/fix`.
# The comments favour UK English and aim to give future maintainers a quick
# reminder of why each function exists and how it cooperates with the rest
# of the app.

# ---------------------------------------------------------------------------
# Unified CI helper for the fixdecoder project
#
#   scripts/ci.sh build             – compile binary (was build.sh → build)
#   scripts/ci.sh unit-test         – unit tests + coverage  (was build.sh → unit)
#   scripts/ci.sh integration-test  – integration tests      (was build.sh → integration)
#   scripts/ci.sh scan              – SonarQube scan         (was scan.sh)
#
# Every build-related target runs the common preparation steps that lived
# in build.sh:  setup_environment → install_dependencies → tidy
# ---------------------------------------------------------------------------

set -eo pipefail

# ──────────────────────────────────────────────────────────────
#  Constants
# ──────────────────────────────────────────────────────────────
MODULES=(
	"cmd/fixdecoder"
	"decoder"
	"fix"
	"fix/fix40"
	"fix/fix41"
	"fix/fix42"
	"fix/fix43"
	"fix/fix44"
	"fix/fix50"
	"fix/fix50SP1"
	"fix/fix50SP2"
	"fix/fixT11"
)

declare common_preparation=false
declare unit_tests=false
declare integration_tests=false
declare code_scan=false

function log_message {
  local message=$1
  echo -e "\n\033[1;32m${message}\033[0m"
}

function setup_environment() {
  local go_path

  log_message ">> Setting up environment"
  go_path=$(go env GOPATH)
  export GOPATH="${go_path}"
  export PATH="${go_path}/bin:$PATH"

  return 0
}

function preferred_remote_name() {
  if git remote get-url github >/dev/null 2>&1; then
    echo "github"
    return
  fi

  if git remote get-url origin >/dev/null 2>&1; then
    echo "origin"
    return
  fi

  return 1
}

function preferred_remote_url() {
  local remote
  remote=$(preferred_remote_name) || return 1
  git remote get-url "$remote"
}

function latest_tag() {
  git tag --sort=-version:refname | head -n 1

  return 0
}

function install_dependencies() {
  log_message ">> Installing test dependencies"
  go install github.com/jstemmer/go-junit-report/v2@latest

  return 0
}

function tidy() {
  log_message ">> Running go mod tidy in all modules"
  go mod tidy
  go mod download

  return 0
}

function generate_fix() {
  log_message ">> Auto-Generating FIX dictionary"
  chmod +x ./resources/generate_fix_go.sh
  ./resources/generate_fix_go.sh

  return 0
}

function unit_tests() {
  local report_dir
  local abs_report_path
  local report_name

  if [[ $unit_tests == true ]]; then
    return
  fi

  log_message ">> Running unit tests"
  mkdir -p reports
  rm -f coverage.out
  report_dir=$(cd reports && pwd)
  for module in "${MODULES[@]}"; do
      log_message " - Testing $module"
      abs_report_path="${report_dir}/coverage-$(basename "$module").out"
      cd "$module"
      go test -v -covermode=atomic -coverprofile="${abs_report_path}" .
      cd - >/dev/null
  done

  log_message ">> Merging coverage reports"
  echo "mode: atomic" > reports/coverage.out
  find . -name 'coverage-*.out' -exec tail -n +2 {} \; >> reports/coverage.out

  log_message ">> Generating JUnit test reports per module"
  mkdir -p reports
  for module in "${MODULES[@]}"; do
      report_name=$(echo "$module" | tr / -)
      printf " - Creating report for %s\n" "$report_name"
      abs_report_path="${report_dir}/test-report-${report_name}.xml"
      cd "$module"
      go test -json . | go-junit-report > "${abs_report_path}"
      cd - >/dev/null
  done

  log_message ">> Generating unit test report"
  go test -json ./... | go-junit-report > reports/unit-test-report.xml

  log_message ">> Generating HTML coverage report"
  go tool cover -html=reports/coverage.out -o reports/coverage.html
  log_message "HTML report available at reports/coverage.html"

  unit_tests=true
  return 0
}

function compile_binary() {
  local remote
  local tag
  local version
  local branch
  local short_sha
  local url
  local target_os
  local target_arch
  local build_tag=""

  # ensure the bin directory exists
  mkdir -p ./bin

  # ensure your tags are fetched
  remote=$(preferred_remote_name) || true
  if [[ -n "${remote:-}" ]]; then
    git fetch "$remote" --tags --force || true
  fi

  # Grab the highest version tag available, even in shallow CI clones.
  tag=$(latest_tag)
  version=${tag:="v0.0.0"}
  [[ -n "$(git status --porcelain)" ]] && version="${version}-dirty"

  branch=$(git rev-parse --abbrev-ref HEAD)
  short_sha=$(git rev-parse --short HEAD)

  url=$(preferred_remote_url 2>/dev/null || true)

  log_message ">> Building the application ${version} (branch: ${branch}, commit: ${short_sha})"
  target_os=${1:-$(go env GOOS)}
  target_arch=${2:-$(go env GOARCH)}

  if [[ -z "${1:-}" || -z "${2:-}" ]]; then
    log_message ">> Using default OS: ${target_os}, ARCH: ${target_arch}"
  else
    log_message ">> Building for OS: ${target_os}, ARCH: ${target_arch}"
    build_tag="-${target_os}-${target_arch}-${version//./-}"
  fi


  # build with that version baked in
  env GOOS="${target_os}" GOARCH="${target_arch}" go build -ldflags="-X main.Version=${version} -X main.Branch=${branch} -X main.Sha=${short_sha} -X main.GitUrl=${url}" -o "./bin/fixdecoder${build_tag}" ./cmd/fixdecoder

  return 0
}

function integration_tests() {
  if [[ $integration_tests == true ]]; then
    return
  fi

  log_message ">> Running integration tests"
  mkdir -p reports
  go test -v -tags=integration -covermode=atomic -coverpkg=./... -coverprofile=reports/coverage.integration.out ./...

  integration_tests=true
  return 0
}

# Scan the exact checked-out commit without putting its token in process arguments.
function code_scan() {
  local sonar_token
  local sonar_version

  if [[ "${code_scan:-false}" == true ]]; then
    return
  fi

  log_message ">> SonarQube Scan"
  sonar_token=$(printf '%s' "${SONAR_TOKEN:-}" | tr -d '\r\n')
  if [[ -z "${sonar_token}" ]]; then
    log_message ">> Sonar scan skipped; set SONAR_TOKEN to enable it"
    code_scan=true
    return
  fi

  sonar_version=$(git rev-parse HEAD)
  if command -v sonar-scanner >/dev/null 2>&1; then
    log_message ">> Using local sonar-scanner"
    SONAR_TOKEN="${sonar_token}" sonar-scanner -Dsonar.projectVersion="${sonar_version}" -Dsonar.qualitygate.wait=true "$@"
  else
    log_message ">> Local sonar-scanner not found, falling back to Docker image with bundled Java"
    SONAR_TOKEN="${sonar_token}" docker run --rm \
      -e SONAR_TOKEN \
      -e SONAR_SCANNER_SKIP_JRE_PROVISIONING=true \
      -v "$(pwd):/usr/src" \
      sonarsource/sonar-scanner-cli \
      -Dsonar.projectVersion="${sonar_version}" \
      -Dsonar.qualitygate.wait=true \
      "$@"
  fi

  code_scan=true
  return 0
}

# Helper that runs the common pre-build steps in order
function common_preparation() {
  if [[ $common_preparation == true ]]; then
    return
  fi

  setup_environment
  install_dependencies
  tidy

  common_preparation=true
}

# Argument dispatcher
if [[ $# -eq 0 ]]; then
  log_message "usage: $0 {all|build|build-all|unit-test|integration-test|scan} [...]"
  exit 1
fi

if [[ "$1" == "scan" ]]; then
  code_scan "${@:2}"
  exit 0
fi

for target in "$@"; do
  case "$target" in
    all)
      common_preparation
      compile_binary
      unit_tests
      integration_tests
      code_scan
      ;;
    build)
      common_preparation
      compile_binary
      ;;
    build-all)
      common_preparation
      compile_binary
      compile_binary darwin arm64
      compile_binary linux arm64
      compile_binary linux amd64
      compile_binary windows amd64
      ;;
    unit-test)
      common_preparation
      unit_tests
      ;;
    integration-test)
      common_preparation
      integration_tests
      ;;
    scan)
      code_scan
      ;;
    *)
      log_message "Unknown target: $target"
      log_message "usage: $0 {all|build|build-all|unit-test|integration-test|scan} [...]"
      exit 1
      ;;
  esac
done
