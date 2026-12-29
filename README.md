<p align="center">
  <img src="Support/Icons/icon_256x256.png" width="96" height="96" alt="Clonely Icon" />
</p>

<h1 align="center">Clonely for macOS</h1>

<p align="center">
  Run a second copy of Discord or a supported Electron app, with its own sign-in, settings and icon.
</p>

<p align="center">
  <a href="https://github.com/kiron0/clonely/actions/workflows/ci.yml"><img src="https://github.com/kiron0/clonely/actions/workflows/ci.yml/badge.svg?event=pull_request" alt="CI Status" /></a>
  <img src="https://img.shields.io/badge/macOS-13.0%2B-black?logo=apple" alt="macOS 13+" />
  <img src="https://img.shields.io/badge/Swift-5.10-orange?logo=swift" alt="Swift 5.10" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT license" /></a>
</p>

<p align="center">
  <a href="https://github.com/kiron0/clonely/releases/latest">
    <img src="https://img.shields.io/github/v/release/kiron0/clonely?label=Download%20Clonely%20for%20macOS&style=for-the-badge&color=2EDBB5&labelColor=1a1a1a&logo=apple" alt="Download Clonely for macOS" height="38" />
  </a>
</p>

<p align="center">
  <a href="https://clonely.kiron.dev"><img src="Support/Screenshots/film.webp" width="100%" alt="A short clip from the Clonely film: one app window stretches, splits into a Home account and a Work account, and the two halves become the Clonely logo" /></a>
</p>

<p align="center">
  <b>Run an app twice.</b> Watch the one-minute film on the <a href="https://clonely.kiron.dev">website</a>.
</p>

---

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Support/Screenshots/overview-dark.png" />
    <img src="Support/Screenshots/overview-light.png" width="100%" alt="The Clonely overview with two clones running, tiles to open each clone, and other apps that can be cloned" />
  </picture>
</p>

## Features

- Stay signed in to two or more accounts of the same app, side by side.
- Use the stable Discord desktop app with separate profiles. Allow about 2 GB per clone for Discord’s downloads.
- Give each clone its own name and icon: the original, a badge with a letter such as W or P, or your own image. With Discord, the Dock may show Discord’s own name and icon.
- Open, show and quit clones from the overview, the menu bar panel or a keyboard shortcut.
- Pick a light or dark theme, a background, and how Clonely starts.
- Clone another supported app in one click, or drop it onto the window.
- Get browser sign-ins back in the copy you used last. Discord links are left to macOS.
- Keep clones up to date with the original app; each one updates when it opens. Discord clones get new versions from Discord instead.
- Share the app’s files with the original on disk, thanks to APFS cloning. Only Discord downloads its own copy. A clone’s own data grows as you use it.
- Delete a clone with or without its data. Everything goes to the Trash.
- Optional: duplicate a clone, or back it up to one password-protected file.

<p align="center">
  <img src="Support/Screenshots/clones.png" width="49%" alt="Clones grouped by app, each with its data size and an Open button" />
  <img src="Support/Screenshots/clone.png" width="49%" alt="A clone page with its name, icon choices, data size and sign-in links" />
</p>

## How it works

Cloning, signing, data folders, sign-in links and updates are explained in [How Clonely works](https://clonely.kiron.dev/docs/how-it-works). See [limits and known quirks](https://clonely.kiron.dev/docs/limits) for the full list.

## Limits

A clone is signed on your Mac, not by the app’s maker, so features that check for the maker’s signature only work in the original app:

- **Any app**: passkeys, hardware security keys and Microsoft work sign-in. Sign in with email or Google instead.
- **ChatGPT**: Skydive, Computer Use, ChatGPT Dot, tasks on this Mac, built-in app tools and push notifications. Chats work.
- **Claude**: Local devices.

New clone and each clone’s page list the limits of that app. Use the original for the account that needs one of these features.

## Install

Clonely isn't notarized by Apple (that needs a paid developer account), so macOS asks you to confirm it once.

**Terminal** (no prompt): checks the SHA-256 checksum and code signature, installs in `/Applications`, opens Clonely. Don't use `sudo`. [Read the script](https://clonely.kiron.dev/install).

```bash
curl -fsSL https://clonely.kiron.dev/install | bash
```

**Download**

1. Get the `.dmg` from [Releases](https://github.com/kiron0/clonely/releases/latest) and drag **Clonely** into Applications.
2. Open Clonely. At **“Clonely” Not Opened**, click **Done**.
3. **System Settings › Privacy & Security** › **Open Anyway**, then **Open Anyway** again and your password. On macOS 13 and 14, Control-click Clonely › **Open** instead.

One download works on both Apple silicon and Intel Macs, with macOS 13 or later.

Clonely tells you when a new version is out. Choose **Update**, and it downloads and checks the new version. Then choose **Restart and update** when it suits you. Your clones and their data stay as they are. Versions 1.0.0 and 1.0.1 can’t do this yet, so run the Terminal command once to move on from them.

[Website](https://clonely.kiron.dev) · [Docs](https://clonely.kiron.dev/docs) · [Help](https://clonely.kiron.dev/help) · [Privacy](https://clonely.kiron.dev/privacy) · [Contributing](https://clonely.kiron.dev/docs/contributing) · [Report a problem](https://github.com/kiron0/clonely/issues) · [Buy me a coffee](https://buymeacoffee.com/_thk) · [MIT license](LICENSE) © [Toufiq Hasan Kiron](https://github.com/kiron0)
