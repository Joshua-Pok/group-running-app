# Agent instructions

## Every agent mistake becomes a lint rule, not a prompt

When an agent makes a mistake, don't add a reminder to this file. Add a check that fails when the mistake happens again, in the same pull request as the fix.

Use the first of these that can catch it:

1. An existing rule, switched on or raised to an error: Error Prone in `server/build.gradle.kts`, or the Dart analyzer in `app/analysis_options.yaml`.
2. A test that scans the code, like `app/test/domain_is_plain_dart_test.dart`.
3. A check in `.githooks/pre-commit`, also added to `.github/workflows/ci.yaml` so it can't be skipped.

Before committing the check, reintroduce the mistake and watch the check fail. The failure message must say how to fix it.

## Commits and pull requests

Never credit an AI: no `Co-Authored-By` line for Claude and no "Generated with" line. `.githooks/commit-msg` and CI reject commits that do.
