#!/bin/zsh

set -euo pipefail

repo_root=${0:A:h}
developer_dir=$(xcode-select -p)

build_configuration=release
run_app=0

for argument in "$@"; do
    case "${argument}" in
        debug)
            build_configuration=debug
            ;;
        run)
            run_app=1
            ;;
        *)
            echo "Usage: ${0} [debug] [run]" >&2
            exit 2
            ;;
    esac
done

cd "${repo_root}"

if [[ "${run_app}" -eq 1 ]]; then
    running_pids=$(pgrep -x knook || true)

    if [[ -n "${running_pids}" ]]; then
        print -u2 'Knook is already running.'
        print -u2 '[y] Quit it, build, and launch the new version.'
        print -u2 '[n] Leave it running and build only.'
        read -r "response?Choice [y/n]: "
        case "${response:l}" in
            y|yes)
                for process_id in ${(f)running_pids}; do
                    kill -TERM "${process_id}" 2>/dev/null || true
                done

                for attempt in {1..100}; do
                    if ! pgrep -x knook >/dev/null; then
                        break
                    fi
                    sleep 0.1
                done

                if pgrep -x knook >/dev/null; then
                    echo "Knook did not quit; building without launching." >&2
                    run_app=0
                fi
                ;;
            *)
                echo "Knook left running; building without launching."
                run_app=0
                ;;
        esac
    fi
fi

if [[ -z "${SDKROOT:-}" && "${developer_dir}" == */CommandLineTools ]]; then
    sdkroot="${developer_dir}/SDKs/MacOSX26.5.sdk"

    if [[ ! -d "${sdkroot}" ]]; then
        echo "The macOS 26.5 SDK is required for this Command Line Tools build, but was not found at ${sdkroot}" >&2
        exit 1
    fi

    export SDKROOT="${sdkroot}"
fi

swift build -c "${build_configuration}"

app_executable="${repo_root}/.build/${build_configuration}/knook"
echo "${build_configuration} executable: ${app_executable}"

if [[ "${run_app}" -eq 1 ]]; then
    exec "${app_executable}"
fi
