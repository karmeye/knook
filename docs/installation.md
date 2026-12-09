# Installation

Knook builds and installs locally with Swift Package Manager and the macOS Command Line Tools. Xcode is not required.

## Requirements

- macOS 13 or newer
- The macOS Command Line Tools
- Permission to install apps in `/Applications`

## Install

From the repository directory, run:

```bash
./build.sh install
```

The script builds Knook, packages it as `Knook.app`, and copies it to `/Applications`. It may ask for your Mac password. Launch Knook from Finder or Spotlight.

## Uninstall

From the repository directory, run:

```bash
./build.sh uninstall
```

This quits Knook and removes `Knook.app` from `/Applications`, while keeping its local data.

To also delete the local settings and data from `~/Library/Application Support/knook`, run:

```bash
./build.sh uninstall --remove-data
```

Removing the app may ask for your Mac password.
