# Resolve remaining Sonar findings

## Prerequisites

Findings were checked against the restored main analysis. No credentials are included.

## Steps to reproduce

Run the full SonarCloud main analysis.

## Expected behaviour

No unresolved source or workflow findings.

## Actual behaviour

The restored full scan reports 12 go:S8209 findings.

## Environment

GitHub Actions and SonarCloud on main.

## Fix

Group consecutive Go parameters with matching types in five decoder source files.

## Compatibility and remaining risks

No CLI or public API changes. Hosted checks will confirm the findings clear.
