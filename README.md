<p align="center">
  <img src="icon/AppIcon.png" width="160" alt="Clippington icon">
</p>

<h1 align="center">Clippington</h1>

<h3 align="center">Your screenshots, properly dressed.</h3>


<p align="center">
  Clippington creates polished screenshots of a whole page, an element, or a custom area, for any app on your Mac. <br>
  <br>
  Use CMD + Shift + 2 to capture and automatically style a screenshot with round corners, a border, and a drop shadow. <br>
  When hovering over an element on the page, use the arrow keys to select larger or smaller elements, and shift to add extra padding.
</p>

<p align="center">
  <a href="https://github.com/middleton-ben/clippington/releases/latest/download/Clippington.zip"><b>Download Clippington for Mac</b></a><br>
  <sub>Free · macOS 14 Sonoma or later · Apple Silicon and Intel</sub>
</p>

<p align="center">
  <img src="docs/demo.gif" width="720" alt="A plain screenshot of a Shop gifts button gets rounded corners, padding, a border and a shadow. Then, on apple.com, Clippington outlines the button, widens the outline to the hero text and back, adds padding with Shift, and on a click the styled screenshot flies into the corner thumbnail. Option switches to Draw area and a box dragged around the Apple logo is captured the same way. It ends on both screenshots and the words Clippington, press Command Shift 2 on any Mac app">
</p>

## What it does

The Mac's own screenshot tool can capture a whole window. Clippington goes further.

- **Capture a whole page.** Point at a web page or an app window and click. In a browser, you get the page without the tabs and toolbar around it.
- **Capture one part of a page.** Hold Space and Clippington outlines the button, card, table or panel under your pointer. Click to capture just that.
- **Draw your own area.** Switch from **Auto-select** to **Draw area** with the switch at the bottom of the screen, or press Option, then drag a box around anything, like ⌘⇧4. You can make Draw area the mode Clippington starts in.
- **Styled automatically.** Each screenshot gets a 12px rounded corner, a faint 1px border and a subtle drop shadow. If the thing you capture already has rounder corners, Clippington follows them.
- **Add breathing room.** Hold Shift to add 16px of space around the capture, filled with the colour behind it, so it looks like it was cut out cleanly.
- **Saved and copied.** Screenshots save to your Desktop and are copied to your clipboard, ready to paste. You can save to Downloads as well or instead, or turn saving off if you only ever paste them.
- **A thumbnail to grab.** Each new screenshot appears in the bottom-right corner for a few seconds. Click it to open the file, or drag it straight into Slack, Figma or an email. Right-click it to copy it and delete the file, draw on it with Markup, share it, show it in Finder or move it to the Trash.

## Install it

1. **Download** [Clippington.zip](https://github.com/middleton-ben/clippington/releases/latest/download/Clippington.zip) and double-click it to unzip it.
2. **Drag Clippington into your Applications folder.**
3. **Open Clippington.** The first time, your Mac will show a message that it can't check Clippington for malicious software. Click **Done**. This happens because Clippington is a free app from an individual, not from the App Store. [Why does this happen?](#why-does-my-mac-warn-me-about-clippington)
4. **Allow it to open.** Open **System Settings**, go to **Privacy & Security**, scroll down to the message about Clippington and click **Open Anyway**. Enter your Mac password if asked, then click **Open Anyway** once more.

You only need to do steps 3 and 4 once.

### Give Clippington the two permissions it needs

When Clippington first opens, it asks for two permissions. It can't take screenshots without them.

| Permission | Why Clippington needs it |
|---|---|
| **Screen & System Audio Recording** | To take the screenshot. Clippington only captures when you click, and records no audio. |
| **Accessibility** | To find the edges of the button, card or page under your pointer, so it can outline it. |

For each one, Clippington opens the right page in System Settings. Turn on the switch next to **Clippington**. If your Mac asks you to quit and reopen Clippington, click **Quit & Reopen**.

If Clippington still says it is missing a permission, quit it from the menu bar and open it again.

## How to use it

Clippington lives in your menu bar, at the top right of your screen, as a small bow tie icon. It has no window of its own.

1. **Press ⌘ Command + ⇧ Shift + 2**, or click the menu bar icon and choose **Capture**. The screen dims.
2. **Move your pointer** over what you want. A blue outline shows what will be captured.
3. **Click**, or press **⌘ Command**, to take the screenshot. You hear a shutter sound, and the file appears on your Desktop.

### While you're choosing

| Do this | To |
|---|---|
| Click, or press **⌘ Command** | Take the screenshot |
| Hold **Space** | Outline the single part under your pointer, such as a button, card or panel |
| Hold Space and scroll, or press **↑** and **↓** | Step outward to the larger area around it, or back inward |
| Press **⌥ Option**, or click the switch at the bottom of the screen | Switch between **Auto-select** and **Draw area**. In Draw area, drag a box to capture it |
| Hold **Shift** | Add 16px of matching space around the capture |
| Press **Esc** | Cancel |

### Menu options

Click the menu bar icon for these.

- **Capture**: start a screenshot, the same as pressing ⌘⇧2 or the shortcut you chose.
- **Show Last Screenshot**: show the newest screenshot in Finder.
- **Start in Auto-select** or **Start in Draw Area**: choose which mode the screen opens in when you start a capture. Auto-select is the starting choice. You can still press ⌥ Option to switch.
- **Save to Desktop** and **Save to Downloads**: turn saving to each folder on or off. Desktop is on to begin with. With both on, each screenshot is saved in both places. With both off, a screenshot only goes on your clipboard, and to keep one after all you drag its thumbnail into a folder.
- **Copy to Clipboard**: turn copying on or off. It's on to begin with, and it stays on while both save options are off.
- **Show Thumbnail**: turn the corner thumbnail on or off. It's on to begin with.
- **Change Shortcut…**: choose a different key combination for starting a capture. Press the new combination, then click **Done**. It needs ⌘ Command, ⌃ Control or ⌥ Option, unless it's a function key. **Use ⌘⇧2** puts it back.
- **Launch at Login**: open Clippington automatically when you log in to your Mac.
- **Check for Updates…**: see whether a newer version of Clippington is out.
- **Quit Clippington**

When a new version is out, **Update Available** appears at the top of the menu. Click it to open the download page.

Screenshots are named the same way as the Mac's own, for example `Screenshot 2026-12-17 at 14.05.32.png`.

## Questions

### Why does my Mac warn me about Clippington?

Apple charges developers a yearly fee to have their apps checked and approved, and Clippington is a free personal project that hasn't been through that process. Your Mac shows the warning for any app that hasn't. Clicking **Open Anyway** in Privacy & Security tells your Mac you trust this one.

Clippington's full source code is in this repository if you'd like to check what it does. The only time it connects to the internet is once a day, to ask GitHub whether there's a newer version. It sends nothing about you or your screenshots.

### The outline is around the whole window, not the part I want

Hold **Space** to outline individual parts. If the outline is around something too small or too big, keep holding Space and scroll, or press ↑ and ↓, to step outward and inward.

Some apps don't describe their layout to macOS, and in those Clippington can only outline the whole window. Press **⌥ Option** and drag a box around the part you want instead.

### How do I start Clippington automatically when I log in?

Click Clippington's menu bar icon and choose **Launch at Login**. A tick appears next to it when it's on.

If System Settings opens instead, turn on the switch next to Clippington under **Login Items & Extensions**. Your Mac sometimes asks you to approve a new login item there first.

### How do I update Clippington?

Clippington checks for new versions once a day. When one is out, **Update Available** appears at the top of its menu. You can also choose **Check for Updates…** from the menu at any time.

To update, download the latest version from the link above and replace the old app in your Applications folder. Your Mac treats the new version as a different app, so you'll need to do the **Open Anyway** step and turn the two permissions on again. If Clippington is already listed under a permission, remove it with the **−** button and add it again.

### I used Clipframe. How do I switch to Clippington?

Clippington used to be called Clipframe. Your Mac treats Clippington as a new app, so it doesn't replace Clipframe on its own.

1. Quit Clipframe from its menu bar icon, then drag Clipframe from your Applications folder to the Bin.
2. Install Clippington by following [Install it](#install-it), including turning on its two permissions.
3. If you had Clipframe open at login, choose **Launch at Login** from Clippington's menu.
4. Optionally, remove Clipframe from **Accessibility** and **Screen & System Audio Recording** in **System Settings** → **Privacy & Security**, by selecting it and clicking **−**.

### How do I uninstall Clippington?

Quit it from the menu bar, then drag Clippington from your Applications folder to the Bin. To remove its permissions too, open **System Settings** → **Privacy & Security**, open **Accessibility** and then **Screen & System Audio Recording**, select Clippington in each and click **−**.

## For developers

Clippington is a single Swift file with no dependencies. To build it you need the Xcode Command Line Tools, which you can install with `xcode-select --install`.

```bash
./build.sh
```

This builds `build/Clippington.app` as a universal app. `./build.sh release` also zips it into `dist/Clippington.zip`, which is the file to attach to a GitHub release.

A build signed without a certificate loses its permissions every time you rebuild it, because macOS ties them to the exact build. While you work on it, create a self-signed code-signing certificate named **Clippington Local Signing** in Keychain Access (Certificate Assistant → Create a Certificate, with the type set to Code Signing). `build.sh` uses it when it finds it, and the permissions then survive rebuilds. Release builds never use it, so they behave the same on everyone's Mac.

| Path | What's in it |
|---|---|
| `src/main.swift` | The whole app |
| `build.sh` | Builds the app, and with `release`, the download zip |
| `icon/AppIcon.swift` | Draws the icon. Run `icon/make-icon.sh` after changing it |

You can test the styling on an existing image without taking a screenshot:

```bash
build/Clippington.app/Contents/MacOS/Clippington --style input.png output.png
```

## Licence

[MIT](LICENSE). You're free to use, change and share Clippington.
