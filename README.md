# stuttgart-things/github-workflow-templates

## VERSIONING

Templates are released as semver tags (`v1.0.0`, ...), listed in
[CHANGELOG.md](CHANGELOG.md). Pin a **commit SHA with the tag as a comment**,
never `@main`:

```yaml
uses: stuttgart-things/github-workflow-templates/.github/workflows/call-validate-terraform.yaml@01c34611db706595196ee0ab5e851f8f29f55390 # v1.0.0
```

`@main` changes every consumer's CI with each merge here, without a commit in
the consumer and without a record of which template version a run used. A
bare SHA without the comment cannot be read or bumped.

**Renovate** in the consuming repo proposes the bumps, as reviewable PRs.
`config:recommended` handles `@<sha> # vX.Y.Z` refs, and
`helpers:pinGitHubActionDigests` pins tags to SHAs. One group puts a release
into a single PR, instead of one per workflow:

```json
"packageRules": [
  {
    "matchPackageNames": ["stuttgart-things/github-workflow-templates"],
    "groupName": "github-workflow-templates"
  }
]
```

| Bump | When |
|---|---|
| **major** | anything that can turn a green consumer red: a removed or renamed workflow, action or input, a changed default, a newly required input, changed job behaviour, runner, image or permissions requirements |
| **minor** | a new workflow, action or optional input whose default keeps the old behaviour |
| **patch** | a fix that keeps inputs, defaults and outcome, and docs |

Dependency bumps (Renovate: actions, images, Dagger modules, tool versions in
input defaults) follow the dependency: a major of the dependency, or one
known to change behaviour, is a **major** here. Everything else is collected
as a **minor**, so one release can carry a batch of Renovate merges.

**Since v2.0.0 the templates carry no environment-specific defaults.** These
inputs are required and have no default; pass them explicitly (see
CHANGELOG.md for the migration):

| Template | Required input |
|---|---|
| `call-argocd-bootstrap`, `call-create-vault-issuer`, `call-create-vault-k8s-auth`, `call-flux-bootstrap`, `call-helm-verify`, `call-techdocs`, `call-terraform-vault`, `call-validate-json-schema` | `runs-on` (runner label) |
| `call-comment-preview-url` | `argocd-base-url` (Argo CD UI hostname, no scheme) |
| `call-create-vault-issuer` | `pki-role` (Vault PKI role name) |

**Since v3.0.0 the templates need Dagger 1.0.** Do not set `dagger-version` to
0.21; to stay on 0.21, stay on v2.2.0. `this-test-templates.yaml` runs the
templates that work without secrets on the fixtures in `tests/`.

**One Dagger version per shared runner.** Jobs that share a Docker daemon must
all use the same Dagger version, in every repository. A Dagger CLI removes
engines of other versions when it starts its own, and with them the running
calls of other jobs (stuttgart-things/dagger#385). GitHub-hosted runners are
not affected.

Releasing: add the entry under `Unreleased` in CHANGELOG.md with each PR.
To release, move it under the new version and run
`gh release create vX.Y.Z --target <merge sha> --notes-file <entry>`.
Only `v*` tags are template versions. The older tags (`go-1.13.1`,
`go-1.23.1`, `golang-1.24.0`, `mc2024-05-14`) are frozen snapshots: some
repos still pin them (machineshop, docs, download-install-binary,
install-configure-vault as of 2026-11-25). Do not delete or move them until
those repos are on a `v*` pin.

## REUSABLE WORKFLOW-CALLS

<details><summary>WORFKLOW-FOLDER</summary>

```bash
mkdir -p .github/workflows
```

</details>

<details><summary>TRIGGER</summary>

```yaml
on:
  workflow_dispatch:
  push:
    branches:
      - 'main'
      - 'feature/**'
      - 'fix/**'
  pull_request:
    types: [opened, reopened]
```

</details>


<details><summary>GOLANG BUILD</summary>

```yaml
jobs:
  validate-golang:
    name: Valdiate Golang
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-golang-validation.yaml@01c34611db706595196ee0ab5e851f8f29f55390 # v1.0.0
    with:
      module-name: kaeffken
      environment-name: k8s
      runs-on: my-runner-label
      golint-version: v2.15.0-alpine
      golang-version: "1.27.3"
      accept-linterrors: true
      accept-failedtests: false
      # homerun-url: https://homerun.example.com/generic  # optional, see below
    secrets: inherit
```

The test and build jobs send a homerun message when the caller provides a
`HOMERUN_TOKEN` secret **and** a homerun URL. The URL comes from the optional
`homerun-url` input or, when that is empty, from the caller's `HOMERUN_URL`
configuration variable (repository or organization level). With neither set,
no homerun message is sent.

</details>

<details><summary>KO BUILD (ttl.sh / ghcr.io)</summary>

```yaml
jobs:
  build-image:
    name: Build & Push Image
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-ko-build.yaml@01c34611db706595196ee0ab5e851f8f29f55390 # v1.0.0
    with:
      registry: ghcr.io
      image-repo: ${{ github.repository }}
      tags: pr-${{ github.event.number }}-${{ github.event.pull_request.head.sha }}
      push: true
      build-path: ./cmd/myapp
    secrets: inherit
```

Defaults to `registry: ttl.sh` with a random repo + `tag=latest` for throwaway smoke runs.
When `registry: ghcr.io` the workflow uses `GITHUB_TOKEN` to log in (caller must declare
`packages: write`). The first tag is exposed as the `image-ref` workflow output for
downstream scan/deploy/PR-comment jobs.

**Registry fallback (opt-in).** The default `ttl.sh` keeps scan/test images
out of the target registry, but it is a public service that is sometimes
unreachable. With a fallback, the build retries the primary registry and,
if it still fails, pushes to a scratch package on ghcr.io instead of failing
the run:

| Input | Default | Meaning |
|---|---|---|
| `push-retries` | `0` | extra attempts against `registry` (backoff 15s, 30s, ...) |
| `push-timeout-minutes` | `15` | limit of one attempt including the build, also on the fallback; a longer one is stopped and counts as failed. `0` = no limit |
| `fallback-registry` | `""` (off) | `ghcr.io`; used only when all attempts failed and `push: true` |
| `fallback-image-repo` | `<owner>/ci-scratch-<repo>` | scratch package, never the release image path |

| Output | Meaning |
|---|---|
| `image-ref` | where the image actually is; on fallback `ghcr.io/<owner>/ci-scratch-<repo>:<sha12>-<run_id>-<run_attempt>` (caller `tags` are pushed as well) |
| `registry-used` | `ttl.sh` / `ghcr.io` / ... |

The fallback push is retried once after 10s: the very first push into a
new ghcr.io package can be rejected with `DENIED` while GHCR is still
creating the package. If the retry fails too, the job fails.

A fallback run shows a `::warning::` and a note in the job summary. On
pull requests from forks the fallback is skipped (logged), because a fork's
`GITHUB_TOKEN` cannot write packages. Without
`fallback-registry` and with `push-retries: 0` there is one attempt, and the
job fails if it fails or runs into `push-timeout-minutes`.

With `push-retries: 2` and the default limit a hanging registry costs up to
about 46 minutes before the fallback starts. A repo that builds in a few
minutes should set a lower limit, e.g. `push-timeout-minutes: 5`.

If a release workflow waits for this build (`workflow_run`) and the build
cannot finish, start the release by hand, if it has a `workflow_dispatch`
trigger: `gh workflow run release.yaml --ref main`. The release then runs
without waiting for the image build and its scan. Do not set
`cancel-in-progress: true` on the release's concurrency group: the event of a
cancelled build would cancel the manual release.

The ghcr.io login uses `GITHUB_TOKEN`; the caller job needs `packages: write`
(already required by this template). The scratch package does not expire:
prune it on a schedule (see PRUNE CI-SCRATCH PACKAGES). A new ghcr.io
package is **private**; the scan template cannot pull it with the caller's
`GITHUB_TOKEN` (next section), so make the scratch package public or pass
another token.

</details>

<details><summary>BUILD WITH FALLBACK + TRIVY IMAGE SCAN</summary>

Needs a template release newer than v1.2.0, `push-timeout-minutes` v2.2.0
or newer (see CHANGELOG.md).

```yaml
permissions:
  contents: read

jobs:
  build:
    permissions:
      contents: read
      packages: write   # ghcr.io fallback push
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-ko-build.yaml@<sha> # vX.Y.Z
    with:
      build-path: ./cmd/myapp
      tags: ${{ github.sha }}
      push-retries: 2
      push-timeout-minutes: 5
      fallback-registry: ghcr.io

  scan:
    needs: build
    permissions:
      contents: read
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-dagger-trivy-image-scan.yaml@<sha> # vX.Y.Z
    with:
      image-ref: ${{ needs.build.outputs.image-ref }}
      severity: HIGH,CRITICAL
    secrets:
      # only needed for a private package; not GITHUB_TOKEN (see below)
      registry-password: ${{ secrets.GHCR_READ_TOKEN }}
```

`call-dagger-trivy-image-scan` pulls anonymously unless the optional secret
`registry-password` is set **and** the image ref is on `registry-host`
(default `ghcr.io`); then it hands `registry-username` (default
`github.actor`) and the password to Trivy (`TRIVY_USERNAME`/`TRIVY_PASSWORD`
via the Dagger module's `--registry-user`/`--registry-password`). So the
same caller works for both outcomes: an image on ttl.sh is pulled
anonymously, the token is not sent there. A ref without a host (Docker Hub
short form, e.g. `nginx:1`) never gets credentials. The ref must be a plain
image reference (`[host[:port]/]repo[:tag][@sha256:<digest>]`); anything
else fails the job before the scan.

**Private ghcr.io packages:** the caller's `GITHUB_TOKEN` does not work as
`registry-password`. Inside the template the token only has the template's
`contents: read`, even when the calling job grants `packages: read`, and
the pull fails with `DENIED: requested access to the resource is denied`.
In an ordinary job with `packages: read` the `GITHUB_TOKEN` pulls the same
package fine. Either make the package public (the scan then pulls
anonymously) or store a token that can read the package, e.g. a personal
access token (classic) with `read:packages`, as a repository or
organization secret and pass it explicitly as above. `secrets: inherit`
cannot supply it, because no secret can be named `registry-password`.

Adding `packages: read` to the template itself would make the
`GITHUB_TOKEN` work, but a caller that sets `permissions:` without
`packages: read` would then fail at startup (`startup_failure`), even when
it only scans public images. Because that would break existing callers,
the template is not changed in place.

`ignore-unfixed: true` (default `false`) skips vulnerabilities without a
fix, as Trivy's `--ignore-unfixed` does: only findings with status `fixed`
stay in the uploaded report and count for `fail-on-finding`. A blocking
gate on CRITICAL that does not fail on CVEs nobody can fix yet:

```yaml
    with:
      image-ref: ${{ needs.build.outputs.image-ref }}
      severity: CRITICAL
      fail-on-finding: true
      ignore-unfixed: true
```

The Dagger module has no such flag, so the template filters the exported
JSON report with `jq` (needs `jq` on the runner; GitHub-hosted runners
have it) and gates on the filtered report.

</details>

<details><summary>PUSH KUSTOMIZE OCI BASE</summary>

```yaml
jobs:
  push-kustomize:
    name: Push Kustomize OCI Base
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-push-kustomize.yaml@01c34611db706595196ee0ab5e851f8f29f55390 # v1.0.0
    with:
      kcl-source-dir: kcl
      kcl-profile-file: tests/kcl-deploy-profile.yaml
      kustomize-oci-repo: ghcr.io/${{ github.repository }}-kustomize
      tag: pr-${{ github.event.number }}-${{ github.event.pull_request.head.sha }}
    secrets: inherit
```

Wraps `dagger call -m <kcl-module> push-kustomize-base` for callers that need a
PR-coordinated kustomize artifact on every push (the release-only path lives in
`call-go-release.yaml`). The pushed `address:tag` is exposed as the `artifact-ref`
workflow output.

</details>

<details><summary>CLEANUP PR-TAGGED GHCR ARTIFACTS</summary>

```yaml
on:
  pull_request:
    types: [closed]

jobs:
  cleanup:
    name: Delete PR-tagged GHCR versions
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-cleanup-pr-artifacts.yaml@01c34611db706595196ee0ab5e851f8f29f55390 # v1.0.0
    with:
      packages: |
        myrepo
        myrepo-kustomize
    secrets: inherit
```

Defaults to deleting every GHCR version whose tag starts with `pr-<num>-` for the
closed PR. Set `dry-run: true` first to preview matches. Override `tag-pattern`
for custom tagging schemes. GHCR retains PR-tagged versions forever otherwise,
so wire this up alongside any workflow that pushes `pr-<num>-<sha>` artifacts.

</details>

<details><summary>PRUNE CI-SCRATCH PACKAGES</summary>

The `call-ko-build` fallback pushes to `ghcr.io/<owner>/ci-scratch-<repo>`,
and GHCR keeps those versions forever. Each repo that uses the fallback
prunes its own scratch package on a schedule. Schedule it at a time when
no build of that repo runs: the version list is read once, so a build that
reuses an old platform manifest while the prune deletes it can end up with
a broken image. If a kept image's manifest cannot be read, nothing in that
package is deleted and the job fails, so a lost permission does not stop
pruning unnoticed.

```yaml
on:
  schedule:
    - cron: "17 3 * * 1"   # weekly
  workflow_dispatch:

permissions:
  contents: read

jobs:
  prune:
    permissions:
      packages: write
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-prune-ci-scratch.yaml@<sha> # vX.Y.Z
    with:
      dry-run: true   # set false after one dry run looked right
```

| Input | Default | Meaning |
|---|---|---|
| `packages` | `ci-scratch-<repo>` | comma/newline list; every name must start with `ci-scratch-`, otherwise the job fails before any API call |
| `min-age-days` | `7` | versions updated less than this many days ago are always kept |
| `keep-latest` | `5` | the N most recently updated images are always kept (must be >= 1) |
| `dry-run` | `true` | only list what would be deleted; deletes happen only for exactly `false` |

| Output | Meaning |
|---|---|
| `planned` | versions selected for deletion |
| `deleted` | versions actually deleted (0 in a dry run) |

**What is kept.** An "image" is a tagged version;
`sha256-<digest>.sbom/.sig/.att` attachment tags do not count. Images are
ranked by `updated_at`, not `created_at`: re-tagging an existing digest (a
revert, or a reproducible ko build) only bumps `updated_at`. Kept images are
the `keep-latest` newest plus every image updated within `min-age-days`.
For each kept image the job reads its manifest from the registry and
protects every digest it references (platform manifests may be old,
unchanged versions from earlier builds) and the attachments of the image
and of those children. Everything else is deleted only if it was updated
before `min-age-days` **and** before the oldest of the `keep-latest` images
(minus one hour). A package is never emptied.

If a manifest of a kept image cannot be read, nothing is deleted in that
package (warning). A package that is not found is a warning for the
default name (no fallback push so far) and an error for names set in
`packages`. A failed delete does not stop the run; the job fails at the end.
Runs are serialized per repo (`concurrency`, no cancel).

**Token.** No PAT or App token: the job uses the caller's `GITHUB_TOKEN`
(`packages: write`, which also covers the manifest pulls of a private
package). It can only list and delete versions of packages the caller repo
has the **Admin** role on (Package settings -> Manage Actions access). A
package first pushed by that repo's workflow with `GITHUB_TOKEN` is linked
to that repo; check that the role is Admin. Without access GHCR may answer
404 instead of 403, so a "not found" on a package that exists means: grant
the role. The owner may be an organization or a user. Deleted versions can
be restored from the package settings for 30 days.

`dry-run` defaults to `true` because deletes are not reviewed per run: the
first run shows the plan in the log and the job summary, and the caller
switches it off explicitly.

</details>

<details><summary>YAML LINT</summary>

```yaml
jobs:
  yaml-lint:
    name: Lint yaml files
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-yaml-lint.yaml@feature/add-homerun-task-go
    with:
      runs-on: my-runner-label
      environment-name: k8s
      continue-error: true
      yamllint-version: 1
      lintprofile-path: .yamllint
      artifact-name: yaml-lint
```

</details>

<details><summary>PRE-COMMIT</summary>

```yaml
jobs:
  pre-commit:
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-pre-commit.yaml@<sha> # vX.Y.Z
    with:
      skip-hooks: hadolint-docker   # hooks that need a Docker daemon
      hooks-timeout: 15m            # all hooks together
      timeout-minutes: 30           # each Dagger step, with installations
```

The findings are in the log, the job summary and the artifact
`pre-commit-findings`. `continue-on-error: true` reports failed hooks without
failing the job; hooks that could not run still fail it.

</details>

<details><summary>KCL VALIDATE</summary>

```yaml
jobs:
  kcl-validate:
    name: KCL Validate
    strategy:
      matrix:
        module-dir: [kcl/ansible, kcl/ansible-run, kcl/buildah]
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-kcl-validate.yaml@01c34611db706595196ee0ab5e851f8f29f55390 # v1.0.0
    with:
      module-dir: ${{ matrix.module-dir }}
    secrets: inherit
```

Validates one KCL module directory per call via the `stuttgart-things/dagger/kcl`
module: a formatting check (`kcl fmt` + `git diff --exit-code`, since `kcl fmt`
has no native `--check` flag) and a compile/render check (`validate-kcl`).
Optionally renders the entrypoint with caller-supplied `flat-parameters`
(`-D` key=value) and/or `composition-parameters`
(`params={oxr:{spec:{...}}}`) — parameter values must not contain spaces. Use a
matrix in the caller to cover multiple modules.

</details>

<details><summary>TECHDOCS (BUILD IN CI, PUBLISH TO MINIO)</summary>

Builds Backstage TechDocs with the [techdocs Dagger module](https://github.com/stuttgart-things/dagger/tree/main/techdocs).
PRs only build (a broken `mkdocs.yml` fails the PR); `main` publishes to the
bucket a Backstage with `techdocs.builder: external` reads. The entity path is
read from `catalog-info.yaml` (the entity carrying `backstage.io/techdocs-ref`).

```yaml
on:
  pull_request:
    paths: ["docs/**", "mkdocs.yml", "catalog-info.yaml"]
  push:
    branches: [main]
    paths: ["docs/**", "mkdocs.yml", "catalog-info.yaml"]

jobs:
  techdocs:
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-techdocs.yaml@<sha> # vX.Y.Z
    with:
      runs-on: my-runner-label   # required since v2.0.0, no default
      publish: ${{ github.event_name == 'push' }}
      endpoint: https://minio.example.com
      ca-cert: ${{ vars.TECHDOCS_CA_CERT }}   # PEM, only for a private CA
    secrets:
      TECHDOCS_S3_ACCESS_KEY: ${{ secrets.TECHDOCS_S3_ACCESS_KEY }}
      TECHDOCS_S3_SECRET_KEY: ${{ secrets.TECHDOCS_S3_SECRET_KEY }}
```

</details>

## ACTIONS

<details><summary>SEND MESSAGE TO HOMERUN</summary>

```yaml
jobs:
  send-to-homerun:
    runs-on: my-runner-label
    steps:
      - name: Send Message To Homerun
        uses: stuttgart-things/github-workflow-templates/actions/send-homerun-message@e56df20a75b65628f655a3e1dbe309689094505a # main
        with:
          url: "https://homerun.example.com/generic" # or ${{ vars.HOMERUN_URL }}
          secretToken: "${{ secrets.HOMERUN_TOKEN }}" # Pass the secret
          title: "Test Homerun Title"
          message: "Test Homerun Message"
          severity: "INFO"
          artifacts: "Test Artifact"
          tags: "github,test"
          assigneeName: "patrick"
          assigneeAddress: ""
```

`call-golang-validation.yaml` and `call-terraform-execution.yaml` send their
homerun messages to the URL from their optional `homerun-url` input, falling
back to the caller's `HOMERUN_URL` configuration variable. In a reusable
workflow, `vars` resolves the **caller's** repository/organization variables
([docs](https://docs.github.com/en/actions/reference/workflows-and-actions/variables#configuration-variable-precedence)),
so setting `HOMERUN_URL` once at the organization level is enough. If both are
empty, the homerun step is skipped.

</details>

<details><summary>VERIFY KUSTOMIZE OCI BASE</summary>

Pulls a published kustomize OCI base back out of the registry and checks that
every embedded YAML document inside a ConfigMap still parses.

Both `call-push-kustomize.yaml` and `call-go-release.yaml` run this already —
call it directly only when you push a base some other way.

```yaml
      - name: Verify the pushed base
        uses: stuttgart-things/github-workflow-templates/actions/verify-kustomize-base@01c34611db706595196ee0ab5e851f8f29f55390 # v1.0.0
        with:
          artifact-ref: ghcr.io/stuttgart-things/my-app-kustomize:v1.2.3
          registry-token: ${{ secrets.GITHUB_TOKEN }} # omit for a public package
```

Why it exists: a `ConfigMap` value serialised as a *quoted* multi-line scalar
instead of a block literal (`|`) is still a perfectly valid manifest. YAML folds
the quoted scalar's line breaks into spaces on read, so the embedded document
arrives as one line with its indentation gone. The artifact pushes green, every
manifest validates, and the consuming Pod dies at startup on

```
yaml: mapping values are not allowed in this context
```

That is exactly how `homerun2-git-pitcher:v1.0.0` and
`homerun2-k8s-pitcher:v1.0.0` shipped. Verifying the *pulled* artifact rather
than a local render is deliberate — it is the bytes consumers get, so a defect
introduced by the publishing toolchain is in scope.

</details>


## DEV

<details><summary>ALL TASKS</summary>

```bash
task: Available tasks for this project:
* branch:              Create branch from main
* check:               Run pre-commit hooks
* commit:              Commit + push code into branch
* pr:                  Create pull request into main
* switch-local:        Switch to local branch
* switch-remote:       Switch to remote branch
* tag:                 Tag repo
* tasks:               Select a task to run
```

</details>

<details><summary>SELECT TASK</summary>

```bash
task=$(yq e '.tasks | keys' Taskfile.yaml | sed 's/^- //' | gum choose) && task ${task}
```

</details>

## AUTHORS

```yaml
---
authors:
  - patrick.hermann
```


## LICENSE

<details><summary><b>APACHE 2.0</b></summary>

Copyright 2023 patrick hermann.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.

</details>
