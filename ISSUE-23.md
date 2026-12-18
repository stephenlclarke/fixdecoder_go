# Restore Go Sonar analysis

## Prerequisites

The failure was checked against the latest main workflow and Sonar findings. No credentials are included in this report.

## Steps to reproduce

Run the main Sonar workflow with the previous repository secret.

## Expected behaviour

Analysis completes and reports the actual source quality gate.

## Actual behaviour

CI build and test jobs pass, but the scanner fails with HTTP 403 before analysis.

## Environment

GitHub Actions and SonarCloud on the repository's main branch.

## Fix

Refresh the existing repository secret. Pass scanner credentials through the environment. Give scans an exact Git SHA version and wait for the quality gate. Scope the README workflow badge to main pushes.

## Compatibility and remaining risks

The command-line interface stays compatible. Hosted scans must confirm the refreshed secret and source findings; no gate is disabled. The project uses the Previous version new-code baseline.
