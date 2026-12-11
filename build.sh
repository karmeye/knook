#!/bin/zsh

set -euo pipefail

repo_root=${0:A:h}

build_configuration=release
run_app=0
install_app=0
uninstall_app=0
remove_data=0
executable_name=$(swift package --package-path "${repo_root}" describe | awk '
    /^Products:/ { in_products = 1; next }
    /^Targets:/ { in_products = 0 }
    in_products && /^    Name: / { sub(/^    Name: /, ""); name = $0 }
    in_products && /^        Executable:/ { print name; exit }
')

if [[ -z "${executable_name}" ]]; then
    echo "Could not determine the executable product name from Package.swift" >&2
    exit 1
fi

app_name="${executable_name}"
install_path="/Applications/${app_name}.app"

for argument in "$@"; do
    case "${argument}" in
        debug)
            build_configuration=debug
            ;;
        run)
            run_app=1
            ;;
        install)
            install_app=1
            ;;
        uninstall)
            uninstall_app=1
            ;;
        --remove-data)
            remove_data=1
            ;;
        *)
            echo "Usage: ${0} [debug] [run] [install|uninstall [--remove-data]]" >&2
            exit 2
            ;;
    esac
done

if [[ "${uninstall_app}" -eq 1 ]]; then
    if [[ "${run_app}" -eq 1 || "${install_app}" -eq 1 ]]; then
        echo "Usage: ${0} [debug] [run] [install|uninstall [--remove-data]]" >&2
        exit 2
    fi

    print -u2 'If Launch at login is enabled, cancel this command, turn it off in Knook, and quit Knook before uninstalling. This script cannot unregister the login item.'

    running_pids=$(pgrep -x "${executable_name}" || true)
    if [[ -n "${running_pids}" ]]; then
        for process_id in ${(f)running_pids}; do
            kill -TERM "${process_id}" 2>/dev/null || true
        done

        for attempt in {1..100}; do
            if ! pgrep -x "${executable_name}" >/dev/null; then
                break
            fi
            sleep 0.1
        done

        if pgrep -x "${executable_name}" >/dev/null; then
            print -u2 'Knook did not quit; uninstall stopped.'
            exit 1
        fi
    fi

    if [[ -e "${install_path}" ]]; then
        sudo rm -rf "${install_path}"
    fi
    if [[ "${remove_data}" -eq 1 ]]; then
        rm -rf "${HOME}/Library/Application Support/knook"
        echo "Uninstalled Knook and removed its local data."
    else
        echo "Uninstalled Knook. Local data was kept."
    fi
    exit 0
fi

if [[ "${remove_data}" -eq 1 ]]; then
    echo "Usage: ${0} [debug] [run] [install|uninstall [--remove-data]]" >&2
    exit 2
fi

developer_dir=$(xcode-select -p)

cd "${repo_root}"

if [[ "${run_app}" -eq 1 ]]; then
    running_pids=$(pgrep -x "${executable_name}" || true)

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
                    if ! pgrep -x "${executable_name}" >/dev/null; then
                        break
                    fi
                    sleep 0.1
                done

                if pgrep -x "${executable_name}" >/dev/null; then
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

app_executable="${repo_root}/.build/${build_configuration}/${executable_name}"
echo "${build_configuration} executable: ${app_executable}"

if [[ "${install_app}" -eq 1 ]]; then
    app_bundle="${repo_root}/.build/${build_configuration}/${app_name}.app"
    resource_bundle="${repo_root}/.build/${build_configuration}/knook_AppShell.bundle"

    if [[ ! -d "${resource_bundle}" ]]; then
        echo "Missing Swift package resource bundle at ${resource_bundle}" >&2
        exit 1
    fi

    mkdir -p "${app_bundle}/Contents/MacOS" "${app_bundle}/Contents/Resources"
    cp "${app_executable}" "${app_bundle}/Contents/MacOS/${executable_name}"
    cp "${repo_root}/packaging/macos/Info.plist" "${app_bundle}/Contents/Info.plist"
    cp "${repo_root}/packaging/macos/AppIcon.icns" "${app_bundle}/Contents/Resources/AppIcon.icns"
    ditto "${resource_bundle}" "${app_bundle}/knook_AppShell.bundle"

    info_plist="${app_bundle}/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleExecutable ${executable_name}" "${info_plist}"
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier io.github.karmeye.knook" "${info_plist}"
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString 0.3.0" "${info_plist}"
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion 1" "${info_plist}"

    if [[ "${build_configuration}" == "debug" ]]; then
        echo "Installing debug build over the app at ${install_path}"
    fi
    sudo ditto "${app_bundle}" "${install_path}"
    echo "Installed app: ${install_path}"
fi

if [[ "${run_app}" -eq 1 ]]; then
    if [[ "${install_app}" -eq 1 ]]; then
        if [[ "${build_configuration}" == "debug" ]]; then
            exec "${install_path}/Contents/MacOS/${executable_name}"
        else
            open "${install_path}"
        fi
    else
        exec "${app_executable}"
    fi
fi
