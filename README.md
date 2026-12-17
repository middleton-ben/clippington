<p align="center">
  <img src="icon/AppIcon.png" width="160" alt="Clipframe icon">
</p>

<h1 align="center">Clipframe</h1>

<p align="center">
  Polished screenshots of a whole page or a single part of it, for any app on your Mac.<br>
  Every capture comes out with rounded corners, a fine border and a soft shadow, ready to drop into a doc or a slide.
</p>

<p align="center">
  <a href="https://github.com/middleton-ben/clipframe/releases/latest/download/Clipframe.zip"><b>Download Clipframe for Mac</b></a><br>
  <sub>Free · macOS 14 Sonoma or later · Apple Silicon and Intel</sub>
</p>

<p align="center">
  <img src="docs/demo.gif" width="720" alt="Clipframe on apple.com: the whole page is outlined, holding Space outlines the Shop gifts button, the arrow keys widen the outline to the hero section and step back down to the button, Shift adds padding, and a click saves the button with rounded corners, a fine border and a soft shadow">
</p>

## What it does

The Mac's own screenshot tool can capture a whole window. Clipframe goes further.

- **Capture a whole page.** Point at a web page or an app window and click. In a browser, you get the page without the tabs and toolbar around it.
- **Capture one part of a page.** Hold Space and Clipframe outlines the button, card, table or panel under your pointer. Click to capture just that.
- **Styled automatically.** Each screenshot gets a 12px rounded corner, a faint 1px border and a subtle drop shadow. If the thing you capture already has rounder corners, Clipframe follows them.
- **Add breathing room.** Hold Shift to add 16px of space around the capture, filled with the colour behind it, so it looks like it was cut out cleanly.
- **Saved and copied.** Screenshots save to your Desktop (or Downloads) and are copied to your clipboard, ready to paste.

## Install it

1. **Download** [Clipframe.zip](https://github.com/middleton-ben/clipframe/releases/latest/download/Clipframe.zip) and double-click it to unzip it.
2. **Drag Clipframe into your Applications folder.**
3. **Open Clipframe.** The first time, your Mac will show a message that it can't check Clipframe for malicious software. Click **Done**. This happens because Clipframe is a free app from an individual, not from the App Store. [Why does this happen?](#why-does-my-mac-warn-me-about-clipframe)
4. **Allow it to open.** Open **System Settings**, go to **Privacy & Security**, scroll down to the message about Clipframe and click **Open Anyway**. Enter your Mac password if asked, then click **Open Anyway** once more.

You only need to do steps 3 and 4 once.

### Give Clipframe the two permissions it needs

When Clipframe first opens, it asks for two permissions. It can't take screenshots without them.

| Permission | Why Clipframe needs it |
|---|---|
| **Screen & System Audio Recording** | To take the screenshot. Clipframe only captures when you click, and records no audio. |
| **Accessibility** | To find the edges of the button, card or page under your pointer, so it can outline it. |

For each one, Clipframe opens the right page in System Settings. Turn on the switch next to **Clipframe**. If your Mac asks you to quit and reopen Clipframe, click **Quit & Reopen**.

If Clipframe still says it is missing a permission, quit it from the menu bar and open it again.

## How to use it

Clipframe lives in your menu bar, at the top right of your screen. Its icon is a rounded square between two corner marks, like a one-colour version of the app icon. It has no window of its own.

1. **Press ⌘ Command + ⇧ Shift + 2**, or click the menu bar icon and choose **Capture**. The screen dims.
2. **Move your pointer** over what you want. A blue outline shows what will be captured.
3. **Click**, or press **⌘ Command**, to take the screenshot. You hear a shutter sound, and the file appears on your Desktop.

### While you're choosing

| Do this | To |
|---|---|
| Click, or press **⌘ Command** | Take the screenshot |
| Hold **Space** | Outline the single part under your pointer, such as a button, card or panel |
| Hold Space and scroll, or press **↑** and **↓** | Step outward to the larger area around it, or back inward |
| Hold **Shift** | Add 16px of matching space around the capture |
| Press **Esc** | Cancel |

### Menu options

Click the menu bar icon for these.

- **Capture**: start a screenshot, the same as pressing ⌘⇧2.
- **Show Last Screenshot**: show the newest screenshot in Finder.
- **Save to Desktop** or **Save to Downloads**: choose where screenshots go.
- **Also Copy to Clipboard**: turn copying on or off. It's on to begin with.
- **Launch at Login**: open Clipframe automatically when you log in to your Mac.
- **Check for Updates…**: see whether a newer version of Clipframe is out.
- **Quit Clipframe**

When a new version is out, **Update Available** appears at the top of the menu. Click it to open the download page.

Screenshots are named the same way as the Mac's own, for example `Screenshot 2026-12-17 at 14.05.32.png`.

## Questions

### Why does my Mac warn me about Clipframe?

Apple charges developers a yearly fee to have their apps checked and approved, and Clipframe is a free personal project that hasn't been through that process. Your Mac shows the warning for any app that hasn't. Clicking **Open Anyway** in Privacy & Security tells your Mac you trust this one.

Clipframe's full source code is in this repository if you'd like to check what it does. The only time it connects to the internet is once a day, to ask GitHub whether there's a newer version. It sends nothing about you or your screenshots.

### The outline is around the whole window, not the part I want

Hold **Space** to outline individual parts. If the outline is around something too small or too big, keep holding Space and scroll, or press ↑ and ↓, to step outward and inward.

Some apps don't describe their layout to macOS, and in those Clipframe can only outline the whole window.

### How do I start Clipframe automatically when I log in?

Click Clipframe's menu bar icon and choose **Launch at Login**. A tick appears next to it when it's on.

If System Settings opens instead, turn on the switch next to Clipframe under **Login Items & Extensions**. Your Mac sometimes asks you to approve a new login item there first.

### How do I update Clipframe?

Clipframe checks for new versions once a day. When one is out, **Update Available** appears at the top of its menu. You can also choose **Check for Updates…** from the menu at any time.

To update, download the latest version from the link above and replace the old app in your Applications folder. Your Mac treats the new version as a different app, so you'll need to do the **Open Anyway** step and turn the two permissions on again. If Clipframe is already listed under a permission, remove it with the **−** button and add it again.

### How do I uninstall Clipframe?

Quit it from the menu bar, then drag Clipframe from your Applications folder to the Bin. To remove its permissions too, open **System Settings** → **Privacy & Security**, open **Accessibility** and then **Screen & System Audio Recording**, select Clipframe in each and click **−**.

## For developers

Clipframe is a single Swift file with no dependencies. To build it you need the Xcode Command Line Tools, which you can install with `xcode-select --install`.

```bash
./build.sh
```

This builds `build/Clipframe.app` as a universal app. `./build.sh release` also zips it into `dist/Clipframe.zip`, which is the file to attach to a GitHub release.

A build signed without a certificate loses its permissions every time you rebuild it, because macOS ties them to the exact build. While you work on it, create a self-signed code-signing certificate named **Clipframe Local Signing** in Keychain Access (Certificate Assistant → Create a Certificate, with the type set to Code Signing). `build.sh` uses it when it finds it, and the permissions then survive rebuilds. Release builds never use it, so they behave the same on everyone's Mac.

| Path | What's in it |
|---|---|
| `src/main.swift` | The whole app |
| `build.sh` | Builds the app, and with `release`, the download zip |
| `icon/AppIcon.swift` | Draws the icon. Run `icon/make-icon.sh` after changing it |

You can test the styling on an existing image without taking a screenshot:

```bash
build/Clipframe.app/Contents/MacOS/Clipframe --style input.png output.png
```

## Licence

[MIT](LICENSE). You're free to use, change and share Clipframe.
