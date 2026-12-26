# arc-runner

`ghcr.io/pontiki-ab/arc-runner` is the image of the self-hosted GitHub Actions runners.
Actions Runner Controller (ARC) starts them in Kubernetes.
[The CI runners doc](https://github.com/pontiki-ab/offgrid/blob/main/docs/18_ci_runners.md) describes the whole setup.

## What the image adds

The base is `ghcr.io/actions/actions-runner`.

| Addition | Why |
|---|---|
| `gh`, `make`, `gcc`, `libc6-dev`, `zstd` | Jobs use them and the base image lacks them |
| Patch of `Runner.Worker.dll` | Sends the job's cache traffic to an in-cluster cache server |

The patch comes from [github-actions-cache-server](https://github.com/falcondev-oss/github-actions-cache-server).

- Without it, the runner overwrites `ACTIONS_RESULTS_URL` with GitHub's address on every job.
- The pod sets `ACTIONS_RESULTS_URL` to the cache server's address, with a trailing slash.
- Runner self-update must stay off. An update restores the unpatched file.
- The build fails when a new runner release no longer matches the patch.

## Architecture

amd64 only, because the runners run on amd64 nodes. CI also builds arm64 but publishes nothing.

## Releases

- A change of `Dockerfile` on `main` publishes the next integer tag, such as `3`, and `latest`.
- Renovate in `offgrid-private` and `offgrid` bumps the tag that the cluster runs.
