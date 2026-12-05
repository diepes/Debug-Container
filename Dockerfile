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
        openssl pkg-config \
        jo \
        vim-tiny \
        tcpdump ngrep \
        iproute2 dnsutils iputils-ping telnet \
        procps \
        less \
        python3 python3-venv python3-dev \
        openssh-server ssh-client \
        pv \
        sudo \
        git unzip \
        musl-dev musl-tools \
        libpq-dev \
        libssl-dev \
        linux-libc-dev \
        libkrb5-dev \
        build-essential krb5-multidev \
    && rm -rf /var/lib/apt/lists/* \
    && echo "# apt done." \
    && echo "#Built @ $(date -Is)" >> /info-built.txt

# Pin uv and hardcode archive checksums (from the GitHub release assets) 2025-08
# UV_VERSION 0.9.15 released 2025-12-02 (inline comments are not valid after ARG values)
ARG UV_VERSION=0.9.15
ARG UV_SHA256_X64="2053df0089327569cddd6afea920c2285b482d9b123f5db9f658273e96ab792c"
ARG UV_SHA256_AARCH64="d89430e201f629b203975c605cd6bfe85afc2bc0781d95838e2b5177a03b1545"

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
RUN uv pip install --python "${UV_PY}" pykerberos "pywinrm[kerberos]" pywinrm requests jmespath kubernetes dnspython


# Verify kerberos import at build time
RUN "${UV_PY}" -c "import kerberos; import sys; print('pykerberos OK', getattr(kerberos,'__version__', '?'), sys.version)"

# Azure CLI
RUN DEBIAN_FRONTEND=noninteractive curl -fsSL https://aka.ms/InstallAzureCLIDeb | bash \
    && rm -rf /var/lib/apt/lists/*

# Ansible, plus the Ansible Azure collection (azure.azcollection) used by azure_rm_* modules.
# The collection's requirements.txt pulls in the Azure Python SDK (azure-mgmt-*), ~700MB.
# Remove the collection and requirements install below if Ansible is not used against Azure.
RUN uv pip install --python "${UV_PY}" ansible
# https://galaxy.ansible.com/ui/repo/published/azure/azcollection/ #3.12.0 error ??
RUN ansible-galaxy collection install azure.azcollection==3.4.0 --force
# Azure SDK python deps required by the azure.azcollection modules (largest layer, ~700MB)
RUN uv pip install --python "${UV_PY}" -r ${HOME}/.ansible/collections/ansible_collections/azure/azcollection/requirements.txt

# Install AWS cli
RUN curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "/tmp/awscliv2.zip" &&\
    unzip /tmp/awscliv2.zip -d /tmp &&\
    /tmp/aws/install &&\
    rm -rf /tmp/aws*

# Install terraform switcher
# https://tfswitch.warrensbox.com/Install/
# Simplify tfswitch install ADD will extract local binary from tar.gz
ADD src/terraform_switch/terraform-switcher_v1.10.0_linux_amd64.tar.gz /tmp/tfswitch
RUN ls -l /tmp/tfswitch && mv /tmp/tfswitch/tfswitch /usr/local/bin/tfswitch && chmod +x /usr/local/bin/tfswitch
RUN tfswitch --latest

# Install k8s kubectl
RUN curl -L "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" -o /usr/local/bin/kubectl && chmod +x /usr/local/bin/kubectl

# Install helm
ARG HELM_VERSION=v3.21.3
ARG HELM_SHA256_X64="15e041a93a590dce8100f39385cd98c84a765c9e36aeeb9e2dc6ff9e4769e2e0"
ARG HELM_SHA256_AARCH64="67f58155079ff9ffab98ba5c88daff0ed9b542f3a4732f5dd426dde7dd0f5244"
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

# Install rust
RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
# Copy the Rust binary from the build_rust_aztfexport_rename stage
COPY --from=build_rust_aztfexport_rename /app/target/release/rust_aztfexport_rename /usr/local/bin/rust_aztfexport_rename

# Install nodejs nvm node version manager
ENV NODE_VERSION=22
ENV NVM_DIR="/usr/local/nvm"
RUN mkdir -p $NVM_DIR
# NVM tag=v0.40.3 2025-04-24 - commit "977563e97ddc66facf3a8e31c6cff01d236f09bd"
COPY src/nvm_node_installer/nvm_v0.40.3_20250424.sh $NVM_DIR/nvm.sh
RUN \. "$NVM_DIR/nvm.sh" \
    && nvm install "${NODE_VERSION}" \
    && echo '[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"' >> "${HOME}/.bashrc" \
    && echo '[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"' >> "${HOME}/.bashrc"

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
RUN echo '[ ! -z "$TERM" -a -r /etc/motd ] && cat /etc/issue && cat /etc/motd' >> /etc/bash.bashrc
WORKDIR "/root"

# ENTRYPOINT [ "/entrypoint-default.sh" ]
CMD [ "/usr/bin/env", "bash" ]
