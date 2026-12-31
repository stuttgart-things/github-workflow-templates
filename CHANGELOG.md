# Changelog

Semver; what counts as major / minor / patch is in the README ("Versioning").
Consumers pin `@<sha> # vX.Y.Z`; Renovate proposes the bumps.

## v3.1.0 (2026-12-31)

- `call-pre-commit` (minor): new optional input `timeout-minutes` (default
  `30`) for each Dagger step. Before, a call whose engine was gone kept the
  job running until the 6 h job limit. `hooks-timeout` (default `15m`, as
  before) limits the hooks alone.
- `call-pre-commit`: the linting module decides whether a hook failed, not a
  text search in the output.
- `dagger-version` defaults to `1.0.1`, the modules of `stuttgart-things/dagger`
  to `v1.1.0`. For the modules used here, only kcl differs from `v1.0.0` (see
  v3.0.1).
- `call-go-release`, `call-golang-validation`, `call-push-kustomize` and
  `call-terraform-execution` use the actions of this repository from `v3.0.0`.

## v3.0.1 (2026-12-31)

- `call-push-kustomize`, `call-go-release` and `call-go-microservice-release`:
  the default of the kcl module is `v1.0.1`. With `v1.0.0`, the push of a
  kustomize base failed at the login to every registry with TLS, ghcr.io
  included. If you set the module yourself, move it to `v1.0.1` as well.
  `call-kcl-validate` moves along.
- `call-dagger-security-scan`: `secure-go-version` defaults to `2.31.0`.
  `2.24.6` ships Go 1.26.0 and cannot scan a module that needs a newer Go.

## v3.0.0 (2026-12-30)

Breaking: the templates run on Dagger 1.0.

- `dagger-version` defaults to `1.0.0`, the modules of `stuttgart-things/dagger`
  to `v1.0.0` and those of `stuttgart-things/blueprints` to `v4.0.0`.
  `call-terraform-vault` stays on blueprints `v1.85.0`, whose functions were
  removed later; it works with Dagger 1.0.
- Migration: **remove a `dagger-version` override of 0.21**, together with
  overrides of module versions. A template that gets an older Dagger than its
  module needs now stops with a message that says so. To stay on 0.21, stay on
  template v2.2.0.
- Secrets are passed to Dagger as `env://NAME`. If you pass your own
  `dagger-module` or module version, it has to work with Dagger 1.0.
- The templates call Dagger directly instead of through
  `dagger/dagger-for-github`. The action (v8.4.1) runs `dagger --silent
  version`, which Dagger 1.0 rejects: the second Dagger step of a job, and
  every one on a runner with Dagger 1.0 installed, failed.
- `call-ansible-collection` uses `call-release-artifact` from its own commit
  instead of an older pinned copy.
- `call-repository-linting`: `validate-multiple-technologies` fails if an
  enabled linter cannot run.
- `call-argocd-bootstrap`, `call-create-vault-issuer`,
  `call-create-vault-k8s-auth` and `call-flux-bootstrap`: a failed `kubectl`
  call now fails the job.
- `call-dagger-trivy-image-scan`: scans no longer come from the cache, so the
  gate of `fail-on-finding` takes a second scan.

## v2.2.0 (2026-12-24)

- `call-ko-build` (minor): new optional input `push-timeout-minutes` (default
  `15`, `0` = no limit). It limits each build/push attempt, on the primary
  registry and on the fallback. Before, a registry that accepted the
  connection but never finished the upload (ttl.sh) kept the job running until
  the 6 h job limit, and `push-retries` and `fallback-registry` never got
  their turn (#247). A build that needs more than 15 minutes per attempt must
  raise the limit.

## v2.1.0 (2026-12-23)

- `call-go-release`, `call-stage-image`: pin the Dagger CLI with the new
  optional input `dagger-version` (default `0.21.12`, as in the other
  templates) and pass secrets as `env://NAME`. Both installed the latest
  Dagger; v1.0.0 rejects `env:NAME`, so releases failed since 2026-12-21
  (#279).

## v2.0.0 (2026-12-11)

Breaking (major, v2.0.0): the templates no longer ship environment-specific
defaults or option lists. Callers that relied on a removed default must now
pass the value explicitly: pass the value you previously relied on as the
default (look it up in the template at the version you pin today), or your
own value.

- `runs-on` is now **required, no default** in `call-argocd-bootstrap`,
  `call-create-vault-issuer`, `call-create-vault-k8s-auth`,
  `call-flux-bootstrap`, `call-helm-verify`, `call-techdocs`,
  `call-terraform-vault` and `call-validate-json-schema`. A caller without
  `runs-on` fails at workflow load ("Input required and not supplied").
  Migration: add `runs-on: <your runner label>` to the `with:` block.
- `call-comment-preview-url`: `argocd-base-url` is now **required, no
  default**. Migration: pass the hostname of your Argo CD UI (no scheme).
- `call-create-vault-issuer`: `pki-role` is now **required, no default**.
  Migration: pass the name of your Vault PKI role.
- `call-terraform-vault`: the `lab` input no longer names specific
  environments in its description; in the `workflow_dispatch` trigger it is
  now a free `string` instead of a `choice` with a fixed option list, and
  `workflow_dispatch` gained a required `runs-on` input (before, a dispatched
  run had no runner label at all, because `workflow_call` defaults do not
  apply to `workflow_dispatch`). `workflow_call` callers already pass `lab`
  as a string and only need the `runs-on` change above. Comments and
  examples use generic names.
- `call-terraform-execution`: the deprecated output `tf-output` (always
  empty since v1.4.4) is **removed**. Migration: drop references to
  `needs.<job>.outputs.tf-output`; it never carried a value.
- `call-minio-sync`: the deprecated template is **removed**. References
  pinned to an older commit keep resolving; references to `@main` or to a
  v2 tag fail. Migration: use `call-techdocs` to publish docs to S3/MinIO.
  `call-hugo-build` in this repo still calls the old pinned commit; moving
  it to `call-techdocs` is a follow-up.
- `call-flux-bootstrap`: the `kube-config` description example is
  generic. README examples use a placeholder runner label.

## v1.4.4 (2026-12-10)

- `call-golang-validation`, `call-terraform-execution` (patch): new
  optional input `homerun-url` (default `""`). The "Send Message To
  Homerun" steps use this input and fall back to the caller's
  configuration variable `HOMERUN_URL` (repository or organization level);
  in a reusable workflow `vars` resolves the caller's variables, so an
  organization variable must be visible to the calling repository (e.g.
  visibility "all"). With both empty the step is skipped and does not
  fail. The commented-out homerun block in `call-ansible-collection` uses
  `vars.HOMERUN_URL` too. Behaviour change: callers that set neither the
  input nor the variable no longer send homerun messages (before, the
  endpoint was hard-coded). This is a patch because the organization
  variable is set, so existing callers in the organization keep sending
  without changes; callers outside the organization must set the variable
  or the input. The README examples (homerun action, techdocs) and the
  `hostname-domain` description in `call-comment-preview-url` now use
  `example.com` placeholders. Other inputs, defaults and outputs are
  unchanged.
- `call-golang-validation`, `call-terraform-execution` (patch): the
  `COMMIT:` text of the homerun messages (and of the commented-out block in
  `call-ansible-collection`) used `github.event.head_commit.message`,
  which only exists on `push`, so it was empty on `pull_request` and
  `workflow_dispatch` runs. It now falls back to the PR title, then to the
  commit sha. `push` messages are unchanged.
- `call-terraform-execution` (patch, deprecated output): the output
  `tf-output` pointed at a step that no longer exists (only in a
  commented-out block) and was always empty. It is now explicitly empty
  and marked deprecated; it is kept for compatibility and will be removed
  in a future major release. The dangling job output is removed.

## v1.4.3 (2026-12-10)

Covers the gaps named under "Not covered yet" in v1.4.2: the composite
actions under `actions/` and the `dagger/dagger-for-github` steps.

- `actions/send-homerun-message`, `actions/validate-artifacts` (patch,
  hardening): inputs no longer get pasted into `run:` scripts with `${{ }}`;
  they go through step `env:`. `send-homerun-message` builds the JSON body
  in plain bash (quotes, backslashes and control characters are escaped),
  so it needs no `jq` and also works in job containers without it; field
  names and order and the HTTP request are unchanged. `validate-artifacts`
  passes the registry token to `crane auth login --password-stdin` without
  a trailing newline. Behaviour change: shell variables in inputs, e.g.
  `"${GITHUB_ACTOR}"` or `"${MY_VAR}"` in `with:`, are no longer expanded
  (that expansion also ran `$(...)`); they arrive literally. Use expressions
  instead: `${{ github.actor }}`, `${{ github.repository }}`,
  `${{ env.MY_VAR }}`. This is a patch because no known caller passes
  shell variables in these inputs (the in-repo callers are switched, see
  below). Input names and defaults are unchanged.
- `call-golang-validation`, `call-terraform-execution` (patch): their
  "Send Message To Homerun" steps (and the commented-out one in
  `call-ansible-collection`) now pass `${{ env.* }}` / `${{ github.* }}`
  expressions instead of shell variables, and pin `send-homerun-message`
  to the fixed action above. The README example uses the same pin. The
  messages carry the same values as before. Inputs, defaults and outputs
  are unchanged.
- 24 templates that use `dagger/dagger-for-github` (patch, hardening):
  the action pastes `args`, `call`, `module` and `version` unquoted into
  its own shell script. A new step "Validate inputs handed to
  dagger-for-github" runs before checkout in every job that uses it (in
  `call-terraform-vault` as part of the `Validate-Inputs` job that the
  dagger jobs `needs:`); it checks each caller input ending up there and
  fails the job with `::error::input '<name>'`. Allowed: letters, digits and `. _ / @ : = , + -`;
  inputs that take patterns or URL templates (e.g. `glob`,
  `schema-locations`, `composition-parameters`, `helmfile-ref`) also allow
  `{ } * ? [ ]`, with balanced braces and no `,` or `..` inside braces.
  No value may start with `-`. A rejected value fails the job, also in
  `call-kcl-validate` despite its step-level `continue-on-error`.
  Remaining caveat: `* ? [ ]` in the pattern inputs can still expand
  against files in the checkout into several arguments (this cannot run a
  command). Behaviour change: values with spaces, quotes or other shell
  characters that were accepted before now fail the job. This is a patch
  because no known caller or default passes such a value. Input names,
  defaults and outputs are unchanged.
- `call-minio-sync` (patch, deprecated): the four inputs its sync step
  used but never declared (`endpoint`, `folder`, `s3-alias` default `s3`,
  `site-name`) are now declared. The sync step is skipped unless
  `endpoint`, `folder` and `site-name` are set; before, an empty `folder`
  or `site-name` made the `rclone delete` clean a broader prefix in the
  bucket. The template is deprecated (no active callers, default image can
  no longer be pulled anonymously) and kept only so pinned references keep resolving;
  the README points to the techdocs template instead.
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
