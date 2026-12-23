# yabai+

A tiling window manager for macOS 27 and later on Apple Silicon. It started as a fork of [yabai](https://github.com/asmvik/yabai) and is now a project of its own: no support for older systems, and room for its own layouts, animations and fullscreen mode.

[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE.txt)

yabai+ arranges windows with binary space partitioning and lets you control windows, spaces and displays from the command line. Bind those commands to keys with [skhd](https://github.com/asmvik/skhd) or a similar tool.

<img align="right" width="40%" src="assets/screenshot.png" alt="Two code editor windows tiled side by side by yabai-plus, with a floating terminal window on top">

**Status:** early. There are no releases yet, so build it from source. The command is `yabai-plus`. Commands and config format match yabai. Developed on macOS 27.3.

## Real fullscreen

Fullscreen without a new space. `yabai-plus -m window --toggle real-fullscreen` stretches a window across the whole display, menu bar and camera-notch row included, on the space it is on. While the window has focus, its app hides the menu bar and Dock, or shows them when the mouse reaches the edge. The title bar can go too. A tiled window leaves its tile to the other windows and takes it back when it leaves real fullscreen.

yabai-plus loads a small library into the app for this, so it needs the [scripting addition](#scripting-addition-optional) and one more sudoers row:

```sh
sudo yabai-plus --load-sa                             # installs the library next to the scripting addition
sudo visudo -f /private/etc/sudoers.d/yabai-plus-rfs  # add the row below
```

```
<user> ALL=(root) NOPASSWD: /opt/homebrew/bin/yabai-plus --load-rfs *
```

The path is where the command is on your Mac: `command -v yabai-plus` prints it.

Toggle the focused window, from a key binding for example:

```sh
yabai-plus -m window --toggle real-fullscreen
```

Set the defaults, and pick apps and options with rules in `yabairc`:

```sh
yabai-plus -m config real_fullscreen_menubar  hide   # hide | hover | show
yabai-plus -m config real_fullscreen_dock     hide   # hide | hover | show
yabai-plus -m config real_fullscreen_titlebar on     # off removes the title bar and toolbar

# load it as the app starts, so its green button and ctrl+cmd+f use real fullscreen
yabai-plus -m rule --add app="^Telegram$" real-fullscreen=on titlebar=off menubar=hover
yabai-plus -m rule --add app="^Notes$"    real-fullscreen=on menubar=show dock=show
yabai-plus -m rule --add app="^Finder$"   real-fullscreen=off   # keep it out of this app
```

What to expect:

- Apps in the App Sandbox work, such as TextEdit, Notes and Telegram.
- Apps whose code signature uses library-validation refuse the library, such as Finder, Safari and Chromium-based browsers. Run `yabai-plus --check-rfs` to see which running apps are ready and which need `amfi_get_out_of_my_way=1` in the boot-args (or `yabai-plus --check-rfs <app|path|pid>` for a single app). `--toggle` also prints the reason. Apps running under Rosetta are not supported.
- Once the library is loaded, the green button and ctrl+cmd+f of that app use real fullscreen instead of a fullscreen space until the app quits.
- If loading fails for an app that a rule matched, yabai-plus does not try again until the app restarts. `--toggle` always tries again and shows the error.

Real fullscreen is a port of [RealFullScreen](https://github.com/Christian-SC26/RealFullScreen). Options and rule keys: `man yabai-plus`.

## What's different from yabai

- **Real fullscreen.** A window fills the whole display without a new space, with the menu bar, Dock and title bar hidden. Pick apps and options with rules. See [Real fullscreen](#real-fullscreen).
- **`scroll` and `accordion` layouts.** `scroll` keeps windows in a horizontal row that moves with focus. `accordion` expands the focused window and keeps the title bars of the others in view. Set one with `yabai-plus -m space --layout scroll`. The windows slide to their place if the scripting addition is loaded.
- **A menu and a settings window.** Every setting can be changed in a window, with search and a short explanation, and takes effect at once. See [Settings](#settings).
- **Animated space switch.** `yabai-plus -m config space_animation_duration 0.3` slides to the space you focus, like the swipe of macOS, and `yabai-plus -m config space_animation fade` fades to it instead. It is off by default and needs the scripting addition.
- **Scripting addition on macOS 27.0–27.3.** `sudo yabai-plus --load-sa` works on macOS 27. On 27.2+, where Apple removed the Dock function for moving spaces, `space --move`, `--swap` and `--display` move spaces through the WindowServer instead.
- **Space switching with SIP enabled.** `yabai-plus -m space --focus` works without the scripting addition on macOS 27. Jumps across several spaces land on the right space (7.1.37). The swipe direction follows your natural scrolling setting, or set it with `space_gesture_natural_scrolling`.
- **Focus fixes.** Activating an app switches to its space, even after `space --focus`. Focusing an empty space stays there. Focus and the menu bar stay in sync after Mission Control.
- **Mission Control on macOS 27 (7.2.0).** A swipe down leaves Mission Control on the window under the cursor, like a click. macOS 27.2 activates an app on another space when Mission Control opens ([#7](https://github.com/Christian-SC26/yabai/issues/7)); yabai-plus undoes that, so Mission Control stays on your space.
- **Native macOS tabs in one tile (7.3.0).** With `window_native_tabs on`, the tabs of Terminal, Finder, Ghostty and other apps with native tabs share one tile, so opening, switching and closing tabs no longer changes the layout ([#9](https://github.com/Christian-SC26/yabai/issues/9)).
- **Mouse.** BSP splits resize live while you drag (`mouse_bsp_live_resize`). The mouse event tap runs on its own thread, so clicks are not dropped while an app blocks the Accessibility API.
- **Sessions and layouts.** `yabai-plus -m space --save-session`, `--load-session`, `--save-layout` and `--load-layout` save and restore spaces and window trees.

Full list with issue links: [CHANGELOG.md](CHANGELOG.md).

## Install

Build it from source. This needs the Xcode command line tools:

```sh
git clone https://github.com/Christian-SC26/yabai-plus.git
cd yabai-plus
make install    # optimized build of ./bin/yabai+.app
make sign       # signs it with your Developer ID, or ad hoc without one
ditto "bin/yabai+.app" "/Applications/yabai+.app"
```

Open yabai+ in the Applications folder. It asks for [access to your windows](#access-to-your-windows), and from then on it starts at login.

The command `yabai-plus` is part of the application. To use it in the terminal, in key bindings and in scripts, open **Settings… → Advanced** and click **Install** beside *Command for the terminal*, or link it yourself:

```sh
ln -s "/Applications/yabai+.app/Contents/MacOS/yabai-plus" /opt/homebrew/bin/yabai-plus
```

To update, replace the application and choose **Restart yabai+** in its menu.

### Next to yabai

yabai and yabai+ can be installed at the same time. The command, config, service, sockets and scripting addition have names of their own. Run only one of them at a time though, or both will arrange the same windows:

```sh
yabai --stop-service
yabai-plus --start-service
```

To start from the config you have, copy it and rename the command in it:

```sh
mkdir -p ~/.config/yabai-plus
sed -E 's/(^|[^[:alnum:]_./-])yabai -/\1yabai-plus -/g' ~/.config/yabai/yabairc > ~/.config/yabai-plus/yabairc
chmod +x ~/.config/yabai-plus/yabairc
```

Scripts and key bindings that call `yabai -m` need the new name too. Signals pass the same `YABAI_*` variables as before.

### Access to your windows

macOS has to allow yabai+ to control windows. The window that opens at the first start leads there, and yabai+ goes on by itself as soon as it is allowed:

- **macOS 27.3 and later:** in **System Settings → Privacy & Security → System & App Protection Override** (not *Accessibility*, which is reserved for assistive apps), click **+** below the list and choose yabai+, click **Override System Protections** (the left button, not *Choose Apps*), confirm each item in the review window, and click **Allow System & App Protection Override** so the entry reads *Control your entire Mac and all apps*. Per-app access and *Input Monitoring* are not enough.
- **macOS 27.2 and earlier:** turn on yabai+ in **System Settings → Privacy & Security → Accessibility**.

macOS keeps the access for later versions with the same signature. A build that is only signed ad hoc has to be allowed again after each update.

### Scripting addition (optional)

Some features, such as moving spaces or changing window layers, need the scripting addition injected into Dock.app. That requires [partially disabling SIP](https://github.com/asmvik/yabai/wiki/Disabling-System-Integrity-Protection). Then:

```sh
sudo yabai-plus --load-sa
```

To load it without a password prompt and after every Dock restart, follow [Configure scripting addition](https://github.com/asmvik/yabai/wiki/Installing-yabai-(latest-release)#configure-scripting-addition) in the upstream wiki.

## Settings

<img src="assets/settings.png" width="640" alt="The settings window of yabai+">

The icon in the menu bar changes the layout of the current space, the gaps and the animations. **Settings…** opens a window with everything that `yabai-plus -m config` can change, and so does `yabai-plus --settings`, for example from a key binding. It is part of yabai+ itself: there is no second app to install or to give access to.

Your `yabairc` is only read. What you change in the window goes to `~/.config/yabai-plus/settings`, which is applied after `yabairc`, and the arrow beside a setting takes it back to what `yabairc` says. To hide the icon, drag it out of the menu bar while holding ⌘, or use the switch under **Advanced**. The settings still open with `yabai-plus --settings`.

## Usage

yabai-plus reads `~/.config/yabai-plus/yabairc` on start. Copy the example config as a starting point:

```sh
mkdir -p ~/.config/yabai-plus
cp examples/yabairc ~/.config/yabai-plus/yabairc
```

Common commands:

```sh
yabai-plus -m config layout bsp          # tile windows on all spaces
yabai-plus -m window --focus west        # focus the window to the left
yabai-plus -m space --focus 3            # go to space 3
yabai-plus -m window --space 2           # move the focused window to space 2
yabai-plus -m query --windows --window   # print the focused window as JSON
```

Every command and setting is documented in [doc/yabai-plus.asciidoc](doc/yabai-plus.asciidoc) (`man yabai-plus`). The [upstream wiki](https://github.com/asmvik/yabai/wiki) covers configuration and common setups.

## Requirements and caveats

- macOS 27 or later on Apple Silicon.
- System Settings → Desktop & Dock → Mission Control: turn **on** "Displays have separate Spaces" and turn **off** "Automatically rearrange Spaces based on most recent use".
- Do not disable the Finder desktop (`defaults write com.apple.finder CreateDesktop`). Without it, empty spaces cannot be focused.
- Native tabs of apps such as Finder and Terminal are separate windows to macOS. `window_native_tabs on` tiles the tabs of a window as one.
- Disabling SIP lowers the security of your Mac. Read [Apple's notes on SIP](https://support.apple.com/en-us/HT204899) before you do it. The core features work with SIP enabled.

## On an older macOS or an Intel Mac

Use [asmvik/yabai](https://github.com/asmvik/yabai), or [the macOS 27 fork](https://github.com/Christian-SC26/yabai) that this project comes from. Both still support them.

## License and credits

MIT, see [LICENSE.txt](LICENSE.txt). [Åsmund Vikane](https://github.com/asmvik) created and maintains yabai. [@fools-mate](https://github.com/fools-mate) drew the logo and banner, and [@dominiklohmann](https://github.com/dominiklohmann) wrote much of the documentation.
