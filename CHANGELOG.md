# Changelog

Semver; what counts as major / minor / patch is in the README ("Versioning").
Consumers pin `@<sha> # vX.Y.Z`; Renovate proposes the bumps.

## Unreleased

- `call-terraform-execution` (patch): the "Send Message To Homerun" step
  used `if: always() && ${{ inputs.send-to-homerun }}`. Mixing a bare
  expression with `${{ }}` turns the condition into a string template
  (e.g. `"always() && false"`), which is non-empty and therefore always
  true, so the step ran even with `send-to-homerun: false`. The condition
  is now `always() && inputs.send-to-homerun`. Its message also read
  `github.event.head_ref || github.event.ref_name`, which are not event
  payload fields and were always empty; it now uses
  `github.head_ref || github.ref_name`. Behaviour change: callers with
  `send-to-homerun: false` no longer get a homerun message, and `BRANCH:`
  in the message is now filled. Inputs, defaults and outputs are unchanged.

## v1.4.2 (2026-12-09)

- `call-ko-build` (patch): the push to `fallback-registry` is retried once
  after 10s. The first push into a new ghcr.io package (e.g. the first
  fallback into `ci-scratch-<repo>`) can fail with `DENIED` while GHCR is
  still creating the package; a rerun succeeded. A second failure fails the
  job as before. Inputs, defaults and outputs are unchanged.
- All templates except `call-ko-build` (patch, hardening): inputs, the
  GitHub context and step outputs no longer get pasted into `run:` scripts
  with `${{ }}`; they go through step `env:` and are used as quoted shell
  variables, as `call-ko-build` does since v1.4.1. A value with quotes, `$`
  or backticks can no longer run as shell code. Same for the `script:` of
  `call-git-tag` (tag name now read from `process.env`). Paths and single
  values that were unquoted before are now quoted. Two boolean switches
  that only ever expand to fixed flags (`call-terraform-test` `verbose`,
  `call-validate-terraform` `fmt-check`) stay as expressions. Inputs,
  defaults and outputs are unchanged. Because values are quoted now, a
  multi-word value is one argument: `call-terraform-execution` `operation`
  takes a single word (`apply`/`destroy`), as documented. An empty
  `build-path` in `call-go-release` still means the current directory.
  Not covered yet: the composite actions under `actions/` and the `args`
  of `dagger/dagger-for-github` steps (the action pastes them into its own
  shell script).
- `call-dagger-trivy-image-scan` (docs only): the `registry-password`
  description and the README said that the caller's `GITHUB_TOKEN` with
  `packages: read` on the calling job can pull a private ghcr.io package.
  It cannot: inside the template the token only has the template's
  `contents: read`, so the pull is denied. The text now says so and names
  what works (public package, or a token that is not the `GITHUB_TOKEN`).
  No behaviour change.

## v1.4.1 (2026-12-08)

- `call-ko-build` (patch, hardening): inputs, the GitHub context and step
  outputs no longer get pasted into `run:` scripts with `${{ }}`; they go
  through step `env:` and are used as quoted shell variables (`registry`,
  `image-repo`, `tags`, `push`, `platforms`, `build-path`, the GHCR login
  token and actor, and the job summary values). A value with quotes, `$`
  or backticks can no longer run as shell code. Inputs, defaults and
  outputs are unchanged.

## v1.4.0 (2026-12-08)

- `call-dagger-trivy-image-scan`: optional input `ignore-unfixed` (default
  `false`). Skips vulnerabilities without a fix, as Trivy's
  `--ignore-unfixed` does (only status `fixed` is kept), in the uploaded
  report and in the `fail-on-finding` gate, so a blocking CRITICAL gate
  does not fail on CVEs that have no fix yet. The Dagger module has no such
  argument, so the template filters the exported JSON report with `jq`.
  Default keeps the old behaviour.
- New `call-prune-ci-scratch`: deletes old versions of the `ci-scratch-*`
  container packages that the `call-ko-build` fallback writes to. Inputs
  `packages` (default `ci-scratch-<repo>`; only `ci-scratch-*` names are
  accepted), `min-age-days` (default `7`), `keep-latest` (default `5`
  images, ranked by `updated_at`; the platform manifests they reference,
  read from the registry, and their attachments stay) and `dry-run`
  (default `true`; deletes only for exactly `false`). Outputs `planned`
  and `deleted`. Uses the caller's `GITHUB_TOKEN` with `packages: write`;
  no new secrets.

## v1.3.0 (2026-12-08)

- `call-ko-build`: opt-in registry fallback. New inputs `push-retries`
  (default `0`), `fallback-registry` (default `""` = off; supported
  `ghcr.io`) and `fallback-image-repo` (default
  `<owner>/ci-scratch-<repo>`), new output `registry-used`. When every
  attempt against `registry` fails, the image goes to the scratch package
  with a unique tag `<sha12>-<run_id>-<run_attempt>` (plus the caller's
  tags); `image-ref` points there, and the run shows a warning and a job
  summary note. Skipped on fork pull requests. Defaults keep the old
  behaviour; no new permissions (`packages: write` was already required).
- `call-dagger-trivy-image-scan`: optional secret `registry-password` and
  inputs `registry-username` (default `github.actor`), `registry-host`
  (default `ghcr.io`) to scan private images, e.g. the fallback scratch
  package. Credentials are only used for refs on `registry-host`; without
  the secret the scan pulls anonymously as before. The image ref is now
  read via `env` and must be a plain image reference
  (`[host[:port]/]repo[:tag][@sha256:<digest>]`), so it cannot inject into
  the shell command lines the scan builds. The template's
  permissions are unchanged (`contents: read`); the caller passes its own
  `GITHUB_TOKEN` with `packages: read`.

## v1.2.0 (2026-11-25)

- `call-repository-linting`: new step "Check dagger-module-version" (#234).
  It warns on `dagger-module-version` overrides older than v3. It also fails
  early, with a clear error, when `dagger-version` is older than the module's
  `engineVersion` (v3.12.x needs >= v0.21.9). That combination failed before
  as well, but only after the engine had started. The engine check is best
  effort and is skipped when the module's `dagger.json` cannot be read.

## v1.1.0 (2026-11-25)

Dependency bumps (Renovate), no input changes:

- `stuttgart-things/dagger` modules v0.141.1, `dagger/dagger` CLI v0.21.12
  (all Dagger-based workflows)
- `stuttgart-things/blueprints` v3.12.2 (argocd/flux bootstrap, vault
  issuer/k8s-auth, flux-destroy, repository-linting)
- `controlplaneio-fluxcd/flux-operator` v0.63.1 (`call-flux-destroy`),
  `ghcr.io/fluxcd/flux-cli` v2.10.1 (`call-flux-bootstrap`)
- `joshkeegan/zip` v3.24.4 (`call-release-module`),
  `gofrolist/molecule-action` v2.9.22 (`call-moluecule-test`)
- digests: `actions/setup-go`, `actions/setup-python`,
  `goreleaser/goreleaser-action`, `skitionek/notify-microsoft-teams`, and the
  internal `verify-kustomize-base` pin

Docs: README versioning rules (pinning, Renovate group, major/minor/patch,
dependency bumps), usage examples pinned instead of `@main`, this CHANGELOG.

## v1.0.0 (2026-11-25)

First versioned release, equal to `main` at `01c3461`
(stuttgart-things/github-workflow-templates#235): the reusable workflows in
`.github/workflows/` and the composite actions in `actions/`
(`send-homerun-message`, `validate-artifacts`, `verify-kustomize-base`), as
they were. No behaviour change against `main`.
