# Platform runner image: the upstream Actions runner plus the build tools jobs need, non-root.
FROM ghcr.io/actions/actions-runner:2.339.1
USER root
ARG GO_VERSION=1.23.12
ARG KO_VERSION=0.19.2
ARG CRANE_VERSION=0.22.1
RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates jq unzip git \
 && rm -rf /var/lib/apt/lists/* \
 && curl -fsSL "https://go.dev/dl/go${GO_VERSION}.linux-amd64.tar.gz" | tar -xz -C /usr/local \
 && curl -fsSL "https://github.com/ko-build/ko/releases/download/v${KO_VERSION}/ko_${KO_VERSION}_Linux_x86_64.tar.gz" | tar -xz -C /usr/local/bin ko \
 && curl -fsSL "https://github.com/google/go-containerregistry/releases/download/v${CRANE_VERSION}/go-containerregistry_Linux_x86_64.tar.gz" | tar -xz -C /usr/local/bin crane \
 && curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/aws.zip \
 && unzip -q /tmp/aws.zip -d /tmp && /tmp/aws/install && rm -rf /tmp/aws /tmp/aws.zip
ENV PATH=/usr/local/go/bin:$PATH
USER runner
