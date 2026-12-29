# Debug-Container
[![Architecture diagram](https://gitdiagram.com/diagram-badge.svg)](https://gitdiagram.com/diepes/debug-container?utm_source=readme&utm_medium=badge)

[![Docker Image CI](https://github.com/diepes/Debug-Container/actions/workflows/docker-image.yml/badge.svg?branch=main&event=push)](https://github.com/diepes/Debug-Container/actions/workflows/docker-image.yml)
![Docker Pulls](https://img.shields.io/docker/pulls/diepes/debug)
![Image Size](https://img.shields.io/docker/image-size/diepes/debug/latest)
![Last Push](https://img.shields.io/docker/v/diepes/debug?sort=date)

## Version v0.6.02 (2026-12-06)

Container based on Debian with debug tools added. (--platform=linux/amd64)
The base image is slim; large tools are installed on demand with `add-*.sh` scripts (see below).

- python (uv venv), nvm (node is optional), kubectl, helm, git
- tfswitch + rust_aztfexport_rename + shell scripts (`src/aztfexport/`)
- network tools: ssh, tcpdump, ngrep, dnsutils(dig), etc.

### Optional tools (install at runtime, needs root/sudo and network)

- `add-azure-cli.sh` az azure cli
- `add-aws-cli.sh` aws cli v2
- `add-ansible-and-modules.sh` ansible + azure.azcollection (+ Azure SDK, ~700MB) + pykerberos/pywinrm and their build deps
- `add-terraform.sh [version]` terraform via tfswitch (default latest)
- `add-rust.sh` rust toolchain (minimal profile) + build deps
- `add-node.sh` nodejs v22 via nvm
- `add-all-tools.sh` all of the above

Scripts live in `src/add-tools/`, are idempotent, and can be baked in at build time:

    docker build . -t debug-full \
        --build-arg INSTALL_TOOLS="ansible-and-modules azure-cli aws-cli node terraform rust"

Image size (compressed, as shown on Docker Hub; uncompressed on disk in brackets):

| Image | Compressed (uncompressed) |
|---|---|
| Original (everything baked in, tag 20260712) | ~1000 MiB (6.28 GB) |
| Slim base (this version) | ~175 MiB (~0.8 GB) |
| Slim + all optional tools (`add-all-tools.sh`) | not measured (~4.9 GB) |

Only install the tools you need, the biggest are the azure collection (~700MB), azure cli (~700MB) and rust.

## Usage example: To attach the container to running k8s pod to debug

- Requires k8s >= 1.25 (Aug 2022, ephemeral containers GA; beta and on by default since 1.23, Dec 2021)

 1. Get the name of the pod and the container in the pod to attach to
 2. export POD_NAME="debug"
 3. export POD_NS="vigor"
 4. Create NS if it does not exist. kubectl create namespace ${POD_NS}
 5. Run container in k8s
    1. run full debug container:
       ```
       kubectl run  -n ${POD_NS} ${POD_NAME} -it --rm --restart=Never --image=docker.io/diepes/debug:latest -- bash
       ```
    1. attach debug container to existing container e.g. ingress
       ```sh
       kubectl debug -n ${POD_NS} ${POD_NAME} -it --rm --image=docker.io/diepes/debug:latest [ --target <ContainerNameInPod> ] -- sh
       ```
      * eg
          ```sh
          kubectl debug -n my-namespace -it shared-ingress-nginx-controller-4hmgb --image=docker.io/diepes/debug:latest --target=controller -- bash
          ```
    1. run local debug container
       ```sh
       docker pull --platform linux/amd64 docker.io/diepes/debug:latest
       docker run --rm -it docker.io/diepes/debug:latest bash
       ```
    1. add the aws cli inside a running debug container (needs root/sudo and network)
       ```sh
       add-aws-cli.sh
       aws --version
       ```
    1. run debug container with ssh login
       - add `--env root_password="xyzzz" --entrypoint="/entrypoint-sshd.sh"`
    1. Use container for aztfexport to create terraform config

           export AZTFEXPORT_SUBSCRIPTION_ID="<< SUB >>"
           export AZTFEXPORT_RG="<< RG >>"

           docker run -it --rm --platform=linux/amd64 \
               --volume ${PWD}:/root/tf:ro \
               --volume ${PWD}/aztf_out:/root/tf/aztf_out \
               --env AZTFEXPORT_RG="${AZTFEXPORT_RG}" \
               --env AZTFEXPORT_SUBSCRIPTION_ID="${AZTFEXPORT_SUBSCRIPTION_ID}" \
               --name tfimport \
               diepes/debug

       1. Run Debug container mounting aws folder

              docker run -v ~/.aws:/root/.aws -v ~/.kube:/root/.kube -it diepes/debug

## Software in container

- git, helm, kubectl, ssh, nvm, tfswitch, rust_aztfexport_rename
- optional (add-*.sh): ansible, aws cli, azure cli, node, rust, terraform

# Local test

- build

      docker build . -t debug-local

- run

      docker run -it --rm --platform=linux/amd64 --name debug-local debug-local

- 2nd exec into container

      docker exec -it <container-name-or-id> bash

# Test the add-*.sh scripts

    docker build . -t debug:slim
    tests/test-add-scripts.sh debug:slim                # all add-*.sh tools (auto-discovered)
    tests/test-add-scripts.sh debug:slim aws-cli rust   # selected tools

Run the full CI checks locally before committing (shellcheck, build, tests):

    tests/ci-local.sh              # all tools
    tests/ci-local.sh test aws-cli # one stage (lint|build|test), here one tool

CI runs this same script once (one image build, every tool tested from it) and pushes the tested image only if it passes, see `.github/workflows/docker-image.yml`.
