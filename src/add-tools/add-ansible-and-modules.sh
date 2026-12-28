#!/usr/bin/env bash
# Install Ansible plus the Ansible Azure collection (azure.azcollection) into the uv venv.
# The collection's requirements.txt pulls in the Azure Python SDK (azure-mgmt-*), ~700MB.
# Set ANSIBLE_AZURE_COLLECTION=0 to install Ansible only. Idempotent.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VIRTUAL_ENV="${VIRTUAL_ENV:-/opt/venv}"
UV_PY="${UV_PY:-${VIRTUAL_ENV}/bin/python}"
AZCOLLECTION_VERSION="${AZCOLLECTION_VERSION:-4.3.0}" # 3.12.0 had errors, check 4.x installs cleanly
export UV_NO_CACHE=1

# Compilers and dev libs needed to build pykerberos
"${here}/apt-install.sh" build-essential python3-dev libkrb5-dev krb5-multidev

uv pip install --python "${UV_PY}" ansible pykerberos "pywinrm[kerberos]" pywinrm
"${UV_PY}" -c "import kerberos; import sys; print('pykerberos OK', getattr(kerberos,'__version__', '?'), sys.version)"

if [ "${ANSIBLE_AZURE_COLLECTION:-1}" = "1" ]; then
    # galaxy.ansible.com intermittently returns 503; retry with backoff
    for attempt in 1 2 3 4 5; do
        if "${VIRTUAL_ENV}/bin/ansible-galaxy" collection install "azure.azcollection==${AZCOLLECTION_VERSION}" --force; then
            break
        fi
        [ "${attempt}" -eq 5 ] && { echo "ansible-galaxy failed after ${attempt} attempts" >&2; exit 1; }
        echo "ansible-galaxy attempt ${attempt} failed; retrying in $((attempt * 15))s" >&2
        sleep $((attempt * 15))
    done
    req="${HOME}/.ansible/collections/ansible_collections/azure/azcollection/requirements.txt"
    uv pip install --python "${UV_PY}" -r "${req}"
fi

"${VIRTUAL_ENV}/bin/ansible" --version
