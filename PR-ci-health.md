# Pull Request

## Summary

Refresh the existing repository secret. Pass scanner credentials through the environment. Give scans an exact Git SHA version and wait for the quality gate. Scope the README workflow badge to main pushes.

## Type Of Change

- [x] Bug fix
- [x] Documentation update
- [x] Maintenance or workflow update

## Motivation And Context

See [ISSUE-ci-health.md](ISSUE-ci-health.md). CI build and test jobs pass, but the scanner fails with HTTP 403 before analysis.

## Testing

- [x] Tested locally: Unit and integration tests pass. Bash syntax, ShellCheck, workflow, Markdown and whitespace checks pass.
- [x] Existing regression tests cover the affected behaviour.
- [x] Updated documentation.

Hosted scans and the quality gate will be checked before completion. The repository secret was refreshed without writing its value to source or logs.

## Compatibility and remaining risks

No CLI changes. Hosted authentication and findings need confirmation from the new analysis. The quality gate is retained.

## Contributor Checklist

- [x] Focused change with Conventional Commits.
- [x] Signed commit.
- [x] No credentials or private environment details included.
