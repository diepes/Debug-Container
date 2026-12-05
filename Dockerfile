# Define the platform as a build argument with a default value
ARG PLATFORM=linux/amd64
#--------------------------------------------------------
# Stage 1: Build the Rust executable
FROM --platform=${PLATFORM} rust:slim-trixie AS build_rust_aztfexport_rename
WORKDIR /app
# Copy the Rust project files into the container
COPY ./src/rust_aztfexport_rename /app
# Run tests to ensure the code is correct
RUN cargo test --release --locked --all-targets --all-features
# Build the Rust project in release mode
RUN cargo build --release

#--------------------------------------------------------
# Stage 2: Final image
FROM --platform=${PLATFORM} docker.io/debian:trixie-slim

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        openssl \
        jo \
        vim-tiny \
        tcpdump ngrep \
        iproute2 dnsutils iputils-ping telnet \
        procps \
        less \
        python3 python3-venv \
        openssh-server ssh-client \
        pv \
        sudo \
        git unzip \
    && rm -rf /var/lib/apt/lists/* \
    && echo "# apt done." \
    && echo "#Built @ $(date -Is)" >> /info-built.txt

# Pin uv and hardcode archive checksums (from the GitHub release assets) 2025-08
# UV_VERSION 0.13.13 released 2026-12-04 (inline comments are not valid after ARG values)
ARG UV_VERSION=0.13.13
ARG UV_SHA256_X64="f5721ccf97321af0b405ca7d615a830a332848e3dfb293bcd93e95c829ab37a9"
ARG UV_SHA256_AARCH64="0fde2c32458c8679c6abfd391a99a3c313527d777859ac2331aa9882bff0aa9e"

RUN set -eux; \
    arch="$(uname -m)"; \
    case "$arch" in \
        x86_64|amd64) target="x86_64-unknown-linux-gnu"; sha256="${UV_SHA256_X64}";; \
        aarch64|arm64) target="aarch64-unknown-linux-gnu"; sha256="${UV_SHA256_AARCH64}";; \
        *) echo "unsupported arch: $arch"; exit 1;; \
    esac; \
    base="https://github.com/astral-sh/uv/releases/download/${UV_VERSION}"; \
    asset="uv-${target}.tar.gz"; \
    curl -fsSLo /tmp/uv.tar.gz "${base}/${asset}"; \
    echo "${sha256}  /tmp/uv.tar.gz" | sha256sum -c -; \
    tmpdir="$(mktemp -d)"; \
    tar -xzf /tmp/uv.tar.gz -C "$tmpdir"; \
    install -m 0755 "$tmpdir"/uv /usr/local/bin/uv 2>/dev/null || install -m 0755 "$tmpdir"/*/uv /usr/local/bin/uv; \
    rm -rf "$tmpdir" /tmp/uv.tar.gz; \
    /usr/local/bin/uv --version


# Create python venv with uv
ENV VIRTUAL_ENV=/opt/venv
RUN mkdir -p ${VIRTUAL_ENV}
RUN uv venv ${VIRTUAL_ENV}
ENV PATH="${VIRTUAL_ENV}/bin:$PATH"
ENV UV_PY="${VIRTUAL_ENV}/bin/python"
# Don't keep the uv download cache in image layers
ENV UV_NO_CACHE=1

# Install Python packages with uv (no pip needed)
RUN uv pip install --python "${UV_PY}" requests jmespath kubernetes dnspython
# pykerberos/pywinrm (need compilers and dev libs) are installed by add-ansible-and-modules.sh

# Azure CLI, Ansible, AWS CLI, Terraform, Rust and Node are optional: see src/add-tools/add-*.sh
# (installed at runtime, or at build time with --build-arg INSTALL_TOOLS="...").

# Install terraform switcher (Terraform itself is installed on demand by add-terraform.sh)
# https://tfswitch.warrensbox.com/Install/
# Simplify tfswitch install ADD will extract local binary from tar.gz
ADD src/terraform_switch/terraform-switcher_v1.20.0_linux_amd64.tar.gz /tmp/tfswitch
RUN mv /tmp/tfswitch/tfswitch /usr/local/bin/tfswitch && chmod +x /usr/local/bin/tfswitch && rm -rf /tmp/tfswitch

# Install k8s kubectl
RUN curl -L "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" -o /usr/local/bin/kubectl && chmod +x /usr/local/bin/kubectl

# Install helm
ARG HELM_VERSION=v4.3.2
ARG HELM_SHA256_X64="d1c0278d46beab79582d7e50f5b3dc206944ba8e577cde618513fd07daa53983"
ARG HELM_SHA256_AARCH64="df31cb61680ef728f82c770e5280dd565617bee6b039d37e85c677288be4bbb0"
RUN set -eux; \
    arch="$(uname -m)"; \
    case "$arch" in \
        x86_64|amd64) target="linux-amd64"; sha256="${HELM_SHA256_X64}";; \
        aarch64|arm64) target="linux-arm64"; sha256="${HELM_SHA256_AARCH64}";; \
        *) echo "unsupported arch: $arch"; exit 1;; \
    esac; \
    curl -fsSL "https://get.helm.sh/helm-${HELM_VERSION}-${target}.tar.gz" -o /tmp/helm.tar.gz; \
    echo "${sha256}  /tmp/helm.tar.gz" | sha256sum -c -; \
    tar -xzf /tmp/helm.tar.gz -C /tmp; \
    mv "/tmp/${target}/helm" /usr/local/bin/helm; \
    chmod +x /usr/local/bin/helm; \
    rm -rf /tmp/helm.tar.gz "/tmp/${target}"; \
    helm version --short

# Rust toolchain is optional (add-rust.sh); make cargo available once installed
ENV PATH="/root/.cargo/bin:${PATH}"
# Copy the Rust binary from the build_rust_aztfexport_rename stage
COPY --from=build_rust_aztfexport_rename /app/target/release/rust_aztfexport_rename /usr/local/bin/rust_aztfexport_rename

# nvm (node version manager) is copied in, Node itself is installed on demand by add-node.sh
ENV NODE_VERSION=22
ENV NVM_DIR="/usr/local/nvm"
# NVM tag=v0.41.0 2026-11-04 - commit "4e8758a801eea9479b32a904f31093e410ddaba4"
COPY src/nvm_node_installer/nvm_v0.41.0_20261104.sh $NVM_DIR/nvm.sh

ARG ROOT_PASS="ilovelinux"
# Note: generate encrypted password with $(openssl passwd -6 tm-admin-example)
RUN echo 'root:$(openssl passwd -6 $ROOT_PASS)' | chpasswd --encrypted root \
    && useradd --system --create-home --no-log-init --gid root --groups sudo --uid 1001 --password '$(openssl passwd -6 $ROOT_PASS)' user1001 \
    && useradd --system --create-home --no-log-init --gid root --groups sudo --uid 1000 --password '$(openssl passwd -6 $ROOT_PASS)' user1000 \
    && useradd --system --create-home --no-log-init --gid root --groups sudo  --uid 999 --password '$(openssl passwd -6 $ROOT_PASS)' user999
    # Add default user, to allow sudo if debug container attached to running k8s pod

COPY src/sudoers-debug.txt /etc/sudoers.d/sudoers-debug
COPY src/entrypoint/entrypoint* /
COPY src/motd /etc/motd
COPY src/add-tools/*.sh /usr/local/bin/
# Optional build-time install of tools, space separated: ansible-and-modules azure-cli aws-cli node terraform rust
# e.g. docker build --build-arg INSTALL_TOOLS="ansible-and-modules azure-cli aws-cli node terraform rust" .
ARG INSTALL_TOOLS=""
RUN set -eux; for tool in ${INSTALL_TOOLS}; do "/usr/local/bin/add-${tool}.sh"; done
RUN echo '[ ! -z "$TERM" -a -r /etc/motd ] && cat /etc/issue && cat /etc/motd' >> /etc/bash.bashrc
WORKDIR "/root"

# ENTRYPOINT [ "/entrypoint-default.sh" ]
CMD [ "/usr/bin/env", "bash" ]
