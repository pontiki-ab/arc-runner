# arc-runner

`ghcr.io/pontiki-ab/arc-runner` is the image of the self-hosted GitHub Actions runners.
Actions Runner Controller (ARC) starts them in Kubernetes.
The file `docs/18_ci_runners.md` in the private repo `pontiki-ab/offgrid-private` describes the whole setup.

## What the image adds

The base is `ghcr.io/actions/actions-runner`.

| Addition | Why |
|---|---|
| `gh`, `make`, `gcc`, `g++`, `libc6-dev`, `zstd`, `xz`, `bzip2`, `ss`, `pipx` | Jobs use them and the base image lacks them |
| System libraries of Playwright's Chromium, without a browser | Each repo's lockfile pins its own browser |
| Go, Node, Helm in the tool cache | The `setup-*` actions find them and skip the download |
| `yq`, `golangci-lint`, `hadolint`, `kubeconform`, `shellcheck`, `shfmt`, `actionlint` in `/usr/local/bin` | Linters and tools of the shared workflows |
| `zizmor`, `yamllint`, installed with pipx | Workflow and YAML lint |
| Patch of `Runner.Worker.dll` | Sends the job's cache traffic to an in-cluster cache server |

## Tool cache

The tool cache is the folder where the `setup-*` actions look for a tool before they download it.
`RUNNER_TOOL_CACHE` points at `/opt/hostedtoolcache`. It holds:

- `go/<version>/x64` for `actions/setup-go`
- `node/<version>/x64` for `actions/setup-node`
- `helm/<version>/x64` for `azure/setup-helm`

Each folder has a marker file `x64.complete` next to it. A job that asks for another version downloads it into the
pod, and the download is gone when the pod ends.

## Versions

Each version is an `ARG <NAME>_VERSION=` in the `Dockerfile`. The versions follow the pins in
[`pontiki-ab/gha`](https://github.com/pontiki-ab/gha). A job whose pin differs from the image downloads its own copy.

Renovate bumps every `ARG`:

- Minor and patch updates merge on their own when CI passes.
- A major update waits for a review. Move the `.nvmrc` files of the app repos together with a Node major.
- `kubeconform`, `shellcheck`, `shfmt` and `actionlint` are pinned by hand in gha. Bump them together with gha.
- A `shellcheck` bump fails CI until you also change `SHELLCHECK_SHA256`, because shellcheck publishes no checksum file.

The build checks each download against a checksum. apt packages take the newest version at each build.

## Cache patch

The patch comes from [github-actions-cache-server](https://github.com/falcondev-oss/github-actions-cache-server).

- Without it, the runner overwrites `ACTIONS_RESULTS_URL` with GitHub's address on every job.
- The pod sets `ACTIONS_RESULTS_URL` to the cache server's address, with a trailing slash.
- Runner self-update must stay off. An update restores the unpatched file.
- The build fails when a new runner release no longer matches the patch.

## Architecture

amd64 only, because the runners run on amd64 nodes. The CI build for arm64 reuses the amd64 image and publishes nothing.

## Releases

- A change of `Dockerfile` on `main` publishes the next integer tag, such as `3`, and `latest`.
- Renovate in `offgrid-private` bumps the tag that the cluster runs.
