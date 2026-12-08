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
      runs-on: ghr-kaeffken-skyami-cicd
      golint-version: v2.15.0-alpine
      golang-version: "1.27.3"
      accept-linterrors: true
      accept-failedtests: false
    secrets: inherit
```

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
| `fallback-registry` | `""` (off) | `ghcr.io`; used only when all attempts failed and `push: true` |
| `fallback-image-repo` | `<owner>/ci-scratch-<repo>` | scratch package, never the release image path |

| Output | Meaning |
|---|---|
| `image-ref` | where the image actually is; on fallback `ghcr.io/<owner>/ci-scratch-<repo>:<sha12>-<run_id>-<run_attempt>` (caller `tags` are pushed as well) |
| `registry-used` | `ttl.sh` / `ghcr.io` / ... |

A fallback run shows a `::warning::` and a note in the job summary. On
pull requests from forks the fallback is skipped (logged), because a fork's
`GITHUB_TOKEN` cannot write packages. Without
`fallback-registry` and with `push-retries: 0` the build behaves as before.
The ghcr.io login uses `GITHUB_TOKEN`; the caller job needs `packages: write`
(already required by this template). The scratch package does not expire:
prune it like PR tags (see CLEANUP PR-TAGGED GHCR ARTIFACTS). A new ghcr.io
package is **private**, so the scan job needs credentials (next section).

</details>

<details><summary>BUILD WITH FALLBACK + TRIVY IMAGE SCAN</summary>

Needs a template release newer than v1.2.0 (see CHANGELOG.md).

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
      fallback-registry: ghcr.io

  scan:
    needs: build
    permissions:
      contents: read
      packages: read    # pull a private ghcr.io scratch package
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-dagger-trivy-image-scan.yaml@<sha> # vX.Y.Z
    with:
      image-ref: ${{ needs.build.outputs.image-ref }}
      severity: HIGH,CRITICAL
    secrets:
      registry-password: ${{ secrets.GITHUB_TOKEN }}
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
else fails the job before the scan. The template's own token stays
`contents: read`; the caller's `GITHUB_TOKEN` carries exactly the caller
job's `packages: read`. `secrets: inherit` does not carry `GITHUB_TOKEN`,
so pass it explicitly as above.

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

<details><summary>YAML LINT</summary>

```yaml
jobs:
  yaml-lint:
    name: Lint yaml files
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-yaml-lint.yaml@feature/add-homerun-task-go
    with:
      runs-on: ghr-install-configure-docker-skyami-cicd
      environment-name: k8s
      continue-error: true
      yamllint-version: 1
      lintprofile-path: .yamllint
      artifact-name: yaml-lint
```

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
    uses: stuttgart-things/github-workflow-templates/.github/workflows/call-techdocs.yaml@01c34611db706595196ee0ab5e851f8f29f55390 # v1.0.0
    with:
      publish: ${{ github.event_name == 'push' }}
      endpoint: https://minio.sthings-platform.4sthings.tiab.ssc.sva.de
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
    runs-on: ghr-stuttgart-things-skyami-cicd
    steps:
      - name: Send Message To Homerun
        uses: stuttgart-things/github-workflow-templates/actions/send-homerun-message@01c34611db706595196ee0ab5e851f8f29f55390 # v1.0.0
        with:
          url: "https://homerun.homerun-dev.sthings-vsphere.labul.sva.de/generic"
          secretToken: "${{ secrets.HOMERUN_TOKEN }}" # Pass the secret
          title: "Test Homerun Title"
          message: "Test Homerun Message"
          severity: "INFO"
          artifacts: "Test Artifact"
          tags: "github,test"
          assigneeName: "patrick"
          assigneeAddress: ""
```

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
