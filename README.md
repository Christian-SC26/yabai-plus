# yabai+

A tiling window manager for macOS 27 and later on Apple Silicon. It arranges your windows for you, moves them with real animations, and does what you tell it from the menu bar, the keyboard or a script.

yabai+ continues the idea of [yabai](https://github.com/asmvik/yabai) by [Åsmund Vikane](https://github.com/asmvik), and is built on its code.

[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE.txt)

<img src="assets/layouts.svg" width="820" alt="Three layouts: bsp splits the display, scroll is a row of columns that goes on past the edges, accordion keeps the title bars of the other windows in view">

**Status:** on the way to 1.0. There is no release yet, so build it from source. Developed on macOS 27.3.

## What it does

- **Layouts for each space.** `bsp` splits the display, `scroll` is a row of columns that moves with focus, `accordion` expands one window and keeps the title bars of the others in view, `stack` puts all of them on top of each other, and `float` leaves them to you. A column of `scroll` can hold several windows, sharing its height or as an accordion.
- **Animations that follow your hands.** Windows and spaces move like a spring, at the refresh rate of the display and with their shadows, and yabai+ does not need access to Screen Recording for it. A window that gets another target on its way goes on from there. In `scroll`, the columns follow your fingers on the trackpad.
- **A menu and a settings window.** Every setting has a place there, with search and a short explanation, and takes effect at once. In English and Russian.
- **[Real fullscreen](#real-fullscreen).** A window fills the whole display without a new space, with the menu bar, Dock and title bar hidden.
- **Windows stay where you put them.** After a restart of yabai+, each window is in its place again, with its order, width and zoom.
- **Native tabs in one tile.** With `window_native_tabs on`, the tabs of Terminal, Finder and Ghostty share one tile.
- **[Key bindings](#key-bindings)** for all of this, without another program.
- **Everything is a command.** Focus, move, resize, query as JSON, rules for apps, signals for events. A command takes about 2 ms, so key bindings feel immediate.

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

At the first start it asks how to arrange your windows. You can change that later: click the icon in the menu bar for the space you are on, or open **Settings… → Tiling** for all of them.

To get to know `scroll`, choose **Show an Example** in the menu. It fills a new space with colored windows, one of each kind of column, that say what can be done with them. It goes away without a trace when you end it.

To update, replace the application and choose **Restart yabai+** in its menu.

### The command for the terminal

The command `yabai-plus` is part of the application. To use it in the terminal, in key bindings and in scripts, open **Settings… → Advanced** and click **Install** beside *Command for the terminal*, or link it yourself:

```sh
ln -s "/Applications/yabai+.app/Contents/MacOS/yabai-plus" /opt/homebrew/bin/yabai-plus
```

### Access to your windows

macOS has to allow yabai+ to control windows. The window that opens at the first start leads there, and yabai+ goes on by itself as soon as it is allowed:

- **macOS 27.3 and later:** in **System Settings → Privacy & Security → System & App Protection Override** (not *Accessibility*, which is reserved for assistive apps), click **+** below the list and choose yabai+, click **Override System Protections** (the left button, not *Choose Apps*), confirm each item in the review window, and click **Allow System & App Protection Override** so the entry reads *Control your entire Mac and all apps*. Per-app access and *Input Monitoring* are not enough.
- **macOS 27.2 and earlier:** turn on yabai+ in **System Settings → Privacy & Security → Accessibility**.

macOS keeps the access for later versions with the same signature. A build that is only signed ad hoc has to be allowed again after each update.

### Scripting addition (optional)

Tiling, focus, rules and the settings work without it. Animations, moving spaces, window layers and real fullscreen need a small library in the Dock, and macOS only allows that with parts of System Integrity Protection turned off. **This lowers the security of your Mac.** Read [Apple's notes on SIP](https://support.apple.com/en-us/HT204899) first.

1. Shut down the Mac, hold the power button until the startup options appear, and choose **Options**.
2. Open **Utilities → Terminal**, run this, and restart:

   ```sh
   csrutil enable --without fs --without debug --without nvram
   ```

3. Back in macOS, allow the library to load, and restart once more. If you have boot-args already, add this one to them:

   ```sh
   sudo nvram boot-args=-arm64e_preview_abi
   ```

4. Load it:

   ```sh
   sudo yabai-plus --load-sa
   ```

To load it at every start, without a password, open a file for sudo with `sudo visudo -f /private/etc/sudoers.d/yabai-plus` and add these rows with your user name. The path is what `command -v yabai-plus` prints, and the second row is for real fullscreen:

```
<user> ALL=(root) NOPASSWD: /opt/homebrew/bin/yabai-plus --load-sa
<user> ALL=(root) NOPASSWD: /opt/homebrew/bin/yabai-plus --load-rfs *
```

Then put this at the top of your `yabairc`:

```sh
yabai-plus -m signal --add event=dock_did_restart action="sudo -n yabai-plus --load-sa"
sudo -n yabai-plus --load-sa
```

## Settings

<img src="assets/settings.png" width="640" alt="The settings window of yabai+">

The icon in the menu bar changes the layout of the current space, the gaps and the animations. **Settings…** opens a window with everything that `yabai-plus -m config` can change, and so does `yabai-plus --settings`, for example from a key binding. It is part of yabai+ itself: there is no second app to install.

Your `yabairc` is only read. What you change in the window goes to `~/.config/yabai-plus/settings`, which is applied after `yabairc`, and the arrow beside a setting takes it back to what `yabairc` says. To hide the icon, drag it out of the menu bar while holding ⌘, or use the switch under **Advanced**. The settings still open with `yabai-plus --settings`.

## Key bindings

yabai+ has key bindings of its own. The window at the first start turns them on, and so does **Settings… → Keyboard**, where each of them can be changed by pressing other keys. The usual ones:

| Keys | What they do |
|---|---|
| ⌃⌥ ← → ↑ ↓ | go to the window on that side, or through a stack with ↑ ↓ |
| ⌃⌥⌘ ← → ↑ ↓ | move the window to that side, in `scroll` with its column |
| ⌃⌥ 1 … 9 | go to a space |
| ⌃⌥⌘ 1 … 9 | send the window to a space |
| ⌃⌥ ↩ | make the window as large as the layout, or back |
| ⌃⌥ P | almost as large, so that the next columns of `scroll` still show |
| ⌃⌥ F | take the window out of the layout, or back in |
| ⌃⌥ C | put the window into the column before it, or take it out |
| ⌃⌥ A | turn the column into an accordion, or back |
| ⌃⌥ L | next layout for this space |
| ⌃⌥ B | give all windows the same room |
| ⌃⌥ , | open the settings |

macOS passes only these keys to yabai+, it does not see what else you type. They are off if you never turned them on, so they do not get in the way of skhd. What you change is kept in `~/.config/yabai-plus/keys`.

## Commands and config

A config is not needed, but it keeps rules and signals in one place, and is easy to take to another Mac. yabai+ runs `~/.config/yabai-plus/yabairc` when it starts:

```sh
mkdir -p ~/.config/yabai-plus
cp examples/yabairc ~/.config/yabai-plus/yabairc
```

It is a shell script with the same commands that you can type:

```sh
yabai-plus -m config layout bsp                    # tile windows on all spaces
yabai-plus -m space --layout scroll                # another layout for this space
yabai-plus -m window --focus west                  # focus the window to the left
yabai-plus -m window --space 2                     # move the focused window to space 2
yabai-plus -m window --toggle column               # into the column before it, and out again
yabai-plus -m rule --add app="^Calculator$" manage=off
yabai-plus -m query --windows --window             # the focused window as JSON
```

For key bindings with commands of your own, use [skhd](https://github.com/asmvik/skhd) or a similar tool, [examples/skhdrc](examples/skhdrc) shows how. To try `scroll` and `accordion` with key bindings and put everything back afterwards, run `examples/try-layouts.sh start`.

Every command and setting: [doc/yabai-plus.asciidoc](doc/yabai-plus.asciidoc), or `man yabai-plus`.

## Real fullscreen

Fullscreen without a new space. `yabai-plus -m window --toggle real-fullscreen` stretches a window across the whole display, menu bar and camera-notch row included, on the space it is on. While the window has focus, its app hides the menu bar and Dock, or shows them when the mouse reaches the edge. The title bar can go too. A tiled window leaves its tile to the other windows and takes it back when it leaves real fullscreen.

For this, yabai+ loads a small library into the app, so it needs the [scripting addition](#scripting-addition-optional).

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
- If loading fails for an app that a rule matched, yabai+ does not try again until the app restarts. `--toggle` always tries again and shows the error.

Options and rule keys: `man yabai-plus`. Real fullscreen is a port of [RealFullScreen](https://github.com/Christian-SC26/RealFullScreen).

## Coming from yabai

Your config and scripts keep working, the commands have the same syntax. Copy the config and rename the command in it:

```sh
mkdir -p ~/.config/yabai-plus
sed -E 's/(^|[^[:alnum:]_./-])yabai -/\1yabai-plus -/g' ~/.config/yabai/yabairc > ~/.config/yabai-plus/yabairc
chmod +x ~/.config/yabai-plus/yabairc
```

Scripts and key bindings that call `yabai -m` need the new name too. Signals pass the same `YABAI_*` variables. Both can be installed side by side, but stop the other one with `yabai --stop-service`, or both arrange the same windows. For an older macOS or an Intel Mac, stay with yabai.

## Good to know

- System Settings → Desktop & Dock → Mission Control: turn **on** "Displays have separate Spaces" and turn **off** "Automatically rearrange Spaces based on most recent use".
- Do not turn off the desktop of the Finder (`defaults write com.apple.finder CreateDesktop`). Without it, empty spaces cannot be focused.
- Tabs of apps such as Finder and Terminal are separate windows to macOS, hence `window_native_tabs`.

## License and credits

MIT, see [LICENSE.txt](LICENSE.txt). [Åsmund Vikane](https://github.com/asmvik) created yabai and wrote most of what yabai+ stands on, and [many others](https://github.com/asmvik/yabai/graphs/contributors) helped. [Dominik Lohmann](https://github.com/dominiklohmann) wrote much of the manual.
