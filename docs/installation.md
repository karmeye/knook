# Installation

## Summary

`knook` supports direct installs from GitHub releases.

## Requirements

- macOS 13 or newer
- permission to install apps into `/Applications`

## Install

1. Open the latest release: [GitHub Releases](https://github.com/preetsuthar17/knook/releases/latest)
2. Download the latest DMG
3. Move `knook.app` into `/Applications`
4. Launch `knook` once from `/Applications`

## Troubleshooting

### App does not start after installation

Make sure `knook.app` is in `/Applications`, then try launching it again.

### I want a clean first-time install

Remove the app and all local settings:

```bash
pkill -x knook 2>/dev/null || true
rm -rf /Applications/knook.app
rm -rf ~/Library/Application\ Support/knook
rm -rf ~/Library/Application\ Support/nook
rm -rf ~/Library/Application\ Support/Nook
rm -f ~/Library/Preferences/io.github.preetsuthar17.knook.plist
rm -rf ~/Library/Saved\ Application\ State/io.github.preetsuthar17.knook.savedState
```
Then install knook into `/Applications` again.

## Uninstall

Remove just the app:

```bash
rm -rf /Applications/knook.app
```

Remove the app and all local settings:

```bash
pkill -x knook 2>/dev/null || true
rm -rf /Applications/knook.app
rm -rf ~/Library/Application\ Support/knook
rm -rf ~/Library/Application\ Support/nook
rm -rf ~/Library/Application\ Support/Nook
rm -f ~/Library/Preferences/io.github.preetsuthar17.knook.plist
rm -rf ~/Library/Saved\ Application\ State/io.github.preetsuthar17.knook.savedState
```
