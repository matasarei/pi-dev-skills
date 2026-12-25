# Stacks, CI and Forges

How the skills know which commands to run, and what changes without CI or GitHub.

## Supported Stacks

Nothing in the cycle asks the model which command to run. `lib/profile.sh` works it out once, caches it in `.devskills/profile.json`, and every skill reads that.

**Order of authority — CI, then the manifest, then the language branch, then `null`.** Whatever a `.github/workflows/*` file actually runs is what gates the project, so it wins; the manifest is the fallback; `null` is a real answer and is never replaced by an invention.

| Detected by | Language | Test | Lint | Build / Install |
|---|---|---|---|---|
| `composer.json` + `phpunit.xml` | PHP | `vendor/bin/phpunit` | `php -l` | `composer install` |
| `pyproject.toml`, `pytest.ini`, `conftest.py` | Python | `pytest` | `ruff check` | `pip install` |
| `package.json` | Node | `npm test` | its `lint` script | `npm run build`, `npm ci` |
| `go.mod` | Go | `go test ./...` | `gofmt -l` | `go build ./...` |
| `Cargo.toml` | Rust | `cargo test` | `cargo fmt --check` | `cargo build` |
| `pom.xml` | Java | `mvn -q test` | — | `mvn -q package` |
| `build.gradle(.kts)` | Java/Kotlin | `gradle test` | — | `gradle build` |
| `Gemfile` | Ruby | `rspec` or `rake test` | — | `bundle install` |
| `mix.exs` | Elixir | `mix test` | — | `mix deps.get` |
| `*.sln`, `*.csproj` | .NET | `dotnet test` | — | `dotnet build` |

A stack not in this table still gets a real `test` command whenever its CI names one — that is the point of putting CI first.

**A value read out of the repository is not a command.** `composer.json`'s `vendor-dir` and a CI run line are both files in the checkout, so they are validated before they reach a command string: anything but a plain relative path, or a capture carrying a shell metacharacter, is refused and recorded in `notes`.

### Adding a stack

1. Add a branch to the manifest block in `lib/profile.sh` — the file that identifies it, then `LANGUAGE`, `TEST`, `TEST_SCOPED`, and `LINT`/`BUILD`/`INSTALL` where the stack has an obvious one. Use `set_if_null` so CI still wins.
2. Add a fixture to `evals/lib/profile.sh` via `manifest_case`, asserting the language and both test commands.
3. If the linter is per-file, add its extensions to the whitelist in `lib/lint.sh`, or the command is detected and never invoked.
4. `family` is for `/dev-init` templates and the Moodle version rules only — command detection does not use it, so a new stack does not need one.

## Without CI, or without GitHub

Not every project has CI, and several cannot: a repository on a private GitLab, a self-hosted
forge, or no remote at all. **Seven of the nine skills never need a remote** — `/dev-init`,
`/dev-plan`, `/dev-plan-manual`, `/dev-implement`, `/dev-review`, `/dev-fix` and `/dev-verify`
work in a repository that has never had one. Four of them reach the network only when you point
them at it: `/dev-plan`, `/dev-plan-manual` and `/dev-fix` read an issue you name, `/dev-verify`
checks a URL you pass. The
guarantee was always local: `lib/test.sh` before the commit, `lib/lint.sh` over the changed
files, `lib/findings-check.sh` deleting findings whose evidence is not in the code. CI is a
second opinion, not the first one.

`profile.sh` reports what will actually check a change, so the skills stop implying a second
opinion that is never coming:

| `verification` | Means |
|---|---|
| `ci+container` | CI re-runs it, and locally it runs in the target environment |
| `ci` | CI is the clean-machine check |
| `container` | no CI, but the container is the clean environment |
| `local-only` | **nothing will ever run this anywhere but here** |

CI is detected from GitHub Actions, GitLab CI, CircleCI, Jenkins, Woodpecker, Bitbucket
Pipelines and Azure Pipelines — and where the workflow names a test runner `profile.sh`
recognises, that becomes the `test` command, because it is what actually gates the project. A
bespoke command is not: this repository's own workflow runs `bash evals/run-all.sh`, and its
profile records `test: null`.

**What you lose without CI is one thing: the clean-checkout check.** A local run can pass
because of an uncommitted file, a stale install, or a tool that exists on your machine and
nowhere else — one of this repository's own suites passed on macOS and failed on Ubuntu for
exactly that reason. `lib/verify-clean.sh` is the substitute — [The clean-clone check](mechanics.md#the-clean-clone-check)
says how it works. **When `verification` is `local-only`, a container matters more than usual** —
it is the only clean environment you have.

`/dev-pr` follows the remote rather than assuming GitHub. `pr-info.sh` reports `host:`, `forge:`
(`github`, `gitlab`, `bitbucket`, `gitea`, `other`, `none`) and a `compare-url:` built for that
forge, so a GitLab project gets a merge-request URL and an unknown host gets an honest sentence
instead of a GitHub link that cannot work. `gh` only speaks GitHub, so anywhere else `/dev-pr`
writes the body to `.devskills/pr-body.md` and hands you the URL.
