# check=skip=FromPlatformFlagConstDisallowed
# The image is amd64 only. CI also builds for arm64, and this makes that build reuse the amd64 one.
# hadolint ignore=DL3029
FROM --platform=linux/amd64 ghcr.io/actions/actions-runner:2.339.1@sha256:c42d2486c3e48af611257202bf1616cceaa916d5b56d5a1c84a5a138d206e84f

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# git, jq, unzip and curl come with the base image. gh comes from GitHub's apt repo, because Ubuntu's trails by many
# releases. gcc needs libc6-dev to link, which --no-install-recommends leaves out.
RUN install -d -m 0755 /etc/apt/keyrings \
 && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
 && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" > /etc/apt/sources.list.d/github-cli.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends gh make gcc g++ libc6-dev zstd xz-utils bzip2 iproute2 pipx \
 && rm -rf /var/lib/apt/lists/*

# Binary patch from https://github.com/falcondev-oss/github-actions-cache-server. The runner then writes the job's
# results URL to ACTIONS_RESULTS_ORL, so the ACTIONS_RESULTS_URL that the pod sets survives.
# The greps fail the build when a runner release changes the string and the patch no longer applies.
RUN f=/home/runner/bin/Runner.Worker.dll \
 && sed -i 's/\x41\x00\x43\x00\x54\x00\x49\x00\x4F\x00\x4E\x00\x53\x00\x5F\x00\x52\x00\x45\x00\x53\x00\x55\x00\x4C\x00\x54\x00\x53\x00\x5F\x00\x55\x00\x52\x00\x4C\x00/\x41\x00\x43\x00\x54\x00\x49\x00\x4F\x00\x4E\x00\x53\x00\x5F\x00\x52\x00\x45\x00\x53\x00\x55\x00\x4C\x00\x54\x00\x53\x00\x5F\x00\x4F\x00\x52\x00\x4C\x00/g' "$f" \
 && LC_ALL=C grep -qaP 'A\x00C\x00T\x00I\x00O\x00N\x00S\x00_\x00R\x00E\x00S\x00U\x00L\x00T\x00S\x00_\x00O\x00R\x00L\x00' "$f" \
 && ! LC_ALL=C grep -qaP 'A\x00C\x00T\x00I\x00O\x00N\x00S\x00_\x00R\x00E\x00S\x00U\x00L\x00T\x00S\x00_\x00U\x00R\x00L\x00' "$f"

# The versions follow pontiki-ab/gha. A job that asks for another version downloads it.
# renovate: datasource=golang-version depName=go
ARG GO_VERSION=1.27.5
# renovate: datasource=node-version depName=node versioning=node
ARG NODE_VERSION=26.15.1
# renovate: datasource=github-releases depName=helm/helm
ARG HELM_VERSION=v4.3.3

# setup-go, setup-node and azure/setup-helm read <tool>/<version>/x64 and take it only when x64.complete exists. The
# runner user owns the folder, so a job can add the versions that are missing.
ENV RUNNER_TOOL_CACHE=/opt/hostedtoolcache
WORKDIR /tmp/downloads
RUN go="$RUNNER_TOOL_CACHE/go/$GO_VERSION/x64" \
 && node="$RUNNER_TOOL_CACHE/node/$NODE_VERSION/x64" \
 && helm="$RUNNER_TOOL_CACHE/helm/${HELM_VERSION#v}/x64" \
 && mkdir -p "$go" "$node" "$helm" \
 && f="go$GO_VERSION.linux-amd64.tar.gz" \
 && curl -fsSLO "https://dl.google.com/go/$f" \
 && echo "$(curl -fsSL "https://dl.google.com/go/$f.sha256")  $f" | sha256sum -c - \
 && tar -xzf "$f" -C "$go" --strip-components=1 \
 && f="node-v$NODE_VERSION-linux-x64.tar.xz" \
 && curl -fsSLO "https://nodejs.org/dist/v$NODE_VERSION/$f" \
 && curl -fsSL "https://nodejs.org/dist/v$NODE_VERSION/SHASUMS256.txt" | grep " $f\$" | sha256sum -c - \
 && tar -xJf "$f" -C "$node" --strip-components=1 \
 && f="helm-$HELM_VERSION-linux-amd64.tar.gz" \
 && curl -fsSLO "https://get.helm.sh/$f" \
 && curl -fsSL "https://get.helm.sh/$f.sha256sum" | sha256sum -c - \
 && tar -xzf "$f" -C "$helm" \
 && touch "$go.complete" "$node.complete" "$helm.complete" \
 && chown -R 1001:123 "$RUNNER_TOOL_CACHE" \
 && rm -rf /tmp/downloads/*

# Only the system libraries. Each repo's lockfile pins its own browser.
# renovate: datasource=npm depName=playwright
ARG PLAYWRIGHT_VERSION=1.66.1
RUN PATH="$RUNNER_TOOL_CACHE/node/$NODE_VERSION/x64/bin:$PATH" npx -y "playwright@$PLAYWRIGHT_VERSION" install-deps chromium \
 && rm -rf /var/lib/apt/lists/* /root/.npm

# renovate: datasource=github-releases depName=mikefarah/yq
ARG YQ_VERSION=v4.55.1
# renovate: datasource=github-releases depName=golangci/golangci-lint
ARG GOLANGCI_LINT_VERSION=v2.16.0
# renovate: datasource=github-releases depName=hadolint/hadolint
ARG HADOLINT_VERSION=v2.17.0
# renovate: datasource=github-releases depName=yannh/kubeconform
ARG KUBECONFORM_VERSION=v0.6.7
# shellcheck publishes no checksum file, so a new version needs a new SHELLCHECK_SHA256 by hand.
# renovate: datasource=github-releases depName=koalaman/shellcheck
ARG SHELLCHECK_VERSION=v0.10.0
ARG SHELLCHECK_SHA256=6c881ab0698e4e6ea235245f22832860544f17ba386442fe7e9d629f8cbedf87
# renovate: datasource=github-releases depName=mvdan/sh
ARG SHFMT_VERSION=v3.10.0
# renovate: datasource=github-releases depName=rhysd/actionlint
ARG ACTIONLINT_VERSION=v1.7.7
RUN url=https://github.com/mikefarah/yq/releases/download/$YQ_VERSION \
 && curl -fsSLO "$url/yq_linux_amd64" \
 && curl -fsSL "$url/checksums-bsd" | grep '^SHA256 (yq_linux_amd64) =' | sha256sum -c - \
 && install yq_linux_amd64 /usr/local/bin/yq \
 && url=https://github.com/golangci/golangci-lint/releases/download/$GOLANGCI_LINT_VERSION \
 && d="golangci-lint-${GOLANGCI_LINT_VERSION#v}-linux-amd64" \
 && curl -fsSLO "$url/$d.tar.gz" \
 && curl -fsSL "$url/golangci-lint-${GOLANGCI_LINT_VERSION#v}-checksums.txt" | grep " $d.tar.gz\$" | sha256sum -c - \
 && tar -xzf "$d.tar.gz" \
 && install "$d/golangci-lint" /usr/local/bin/ \
 && url=https://github.com/hadolint/hadolint/releases/download/$HADOLINT_VERSION \
 && curl -fsSLO "$url/hadolint-linux-x86_64" \
 && curl -fsSL "$url/checksums.sha256" | grep '\*hadolint-linux-x86_64$' | sha256sum -c - \
 && install hadolint-linux-x86_64 /usr/local/bin/hadolint \
 && url=https://github.com/yannh/kubeconform/releases/download/$KUBECONFORM_VERSION \
 && curl -fsSLO "$url/kubeconform-linux-amd64.tar.gz" \
 && curl -fsSL "$url/CHECKSUMS" | grep ' kubeconform-linux-amd64.tar.gz$' | sha256sum -c - \
 && tar -xzf kubeconform-linux-amd64.tar.gz kubeconform \
 && install kubeconform /usr/local/bin/ \
 && f="shellcheck-$SHELLCHECK_VERSION.linux.x86_64.tar.xz" \
 && curl -fsSLO "https://github.com/koalaman/shellcheck/releases/download/$SHELLCHECK_VERSION/$f" \
 && echo "$SHELLCHECK_SHA256  $f" | sha256sum -c - \
 && tar -xJf "$f" "shellcheck-$SHELLCHECK_VERSION/shellcheck" \
 && install "shellcheck-$SHELLCHECK_VERSION/shellcheck" /usr/local/bin/ \
 && url=https://github.com/mvdan/sh/releases/download/$SHFMT_VERSION \
 && f="shfmt_${SHFMT_VERSION}_linux_amd64" \
 && curl -fsSLO "$url/$f" \
 && curl -fsSL "$url/sha256sums.txt" | grep " $f\$" | sha256sum -c - \
 && install "$f" /usr/local/bin/shfmt \
 && url=https://github.com/rhysd/actionlint/releases/download/$ACTIONLINT_VERSION \
 && f="actionlint_${ACTIONLINT_VERSION#v}_linux_amd64.tar.gz" \
 && curl -fsSLO "$url/$f" \
 && curl -fsSL "$url/actionlint_${ACTIONLINT_VERSION#v}_checksums.txt" | grep " $f\$" | sha256sum -c - \
 && tar -xzf "$f" actionlint \
 && install actionlint /usr/local/bin/ \
 && rm -rf /tmp/downloads/*

# renovate: datasource=pypi depName=zizmor
ARG ZIZMOR_VERSION=1.33.1
# renovate: datasource=pypi depName=yamllint
ARG YAMLLINT_VERSION=1.38.0
RUN export PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin \
 && pipx install "zizmor==$ZIZMOR_VERSION" \
 && pipx install "yamllint==$YAMLLINT_VERSION" \
 && rm -rf /root/.cache /root/.local
WORKDIR /home/runner

# 1001 is the runner user. hadolint asks for the number.
USER 1001
