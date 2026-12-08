#!/bin/zsh

set -euo pipefail

repo_root=${0:A:h}
developer_dir=$(xcode-select -p)

case "${1:-}" in
    "")
        run_app=0
        ;;
    run)
        run_app=1
        ;;
    *)
        echo "Usage: ${0} [run]" >&2
        exit 2
        ;;
esac

cd "${repo_root}"

if [[ -z "${SDKROOT:-}" && "${developer_dir}" == */CommandLineTools ]]; then
    sdkroot="${developer_dir}/SDKs/MacOSX26.5.sdk"

    if [[ ! -d "${sdkroot}" ]]; then
        echo "The macOS 26.5 SDK is required for this Command Line Tools build, but was not found at ${sdkroot}" >&2
        exit 1
    fi

    export SDKROOT="${sdkroot}"
fi

swift build -c release

app_executable="${repo_root}/.build/release/knook"
echo "Release executable: ${app_executable}"

if [[ "${run_app}" -eq 1 ]]; then
    exec "${app_executable}"
fi
