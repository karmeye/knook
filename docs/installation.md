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

The script quits Knook, removes `Knook.app` from `/Applications`, and deletes its local settings and data from `~/Library/Application Support/knook`. It may ask for your Mac password.
