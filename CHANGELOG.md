# Changelog

All notable changes to this project will be documented in this file.

This project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

The first release will be 1.0. It continues the idea of [yabai](https://github.com/asmvik/yabai), for macOS 27 and later on Apple Silicon.

### What is in it
- **An application**: `yabai+.app` shows at its first start what macOS has to allow, goes on by itself, and asks how to arrange the windows. It has an icon in the menu bar and a window with all settings, in English and Russian. The command `yabai-plus` in it only sends messages and takes about 2 ms
- **Layouts**: `bsp`, `stack`, `float`, and two new ones. `scroll` is a row of columns that moves with focus or the trackpad, with one or several windows in a column, and `accordion` expands one window and keeps the title bars of the others in view
- **Key bindings**: ⌃⌥ with the arrow keys goes between windows, and ⌘ as well moves them. There are 20 actions, each can get other keys in the settings, which also say when macOS uses them already. They are off until they are turned on, at the first start or in the settings, and kept in `~/.config/yabai-plus/keys`
- **An example**: **Show an Example** in the menu fills a new space with colored windows in every kind of column of `scroll`, to try things with. It works with System Integrity Protection turned on as well
- **Animations**: windows, columns and spaces move like a spring, on one thread at the refresh rate of the display, without access to Screen Recording. What is in a window keeps its size while the window changes its own: the frame shows more or less of it, and the new content comes in on the way
- **Real fullscreen**: a window fills the whole display without a new space
- **Places**: after a restart, windows are in their places again, with order, widths, ratios and zoom, and none of them moves while `yabairc` runs
- **Native tabs** of an application in one tile, with `window_native_tabs on`
- **Sessions**: `space --save-session` and `--load-session` for all spaces, `--save-layout` and `--load-layout` for one
- **Spaces** can be focused with System Integrity Protection turned on

### Fixed
- **Crash reports of yabai+** after signals: the process that starts their actions crashed at its end, when all of them ran already
- **Fading of windows** (`window_opacity_duration`): the Dock could read memory that was given back already, and end
- **Undo all changes** gave a space without a layout of its own the default layout that was chosen in the app, not the one of `yabairc`
- **A setting that was changed right before** yabai+ was restarted or ended from its menu was forgotten
- **yabai+ quit within an hour** after its application was moved, or when it looked for an update while one was installed
- **Moving a column** with the key bindings and in the example: left and right were the wrong way round with `scroll_reversed on`, and moved the window up and down in `accordion`
- **Recording a key combination** went on after another section or the search field was clicked, and took what was typed there
- **A number with 20 digits** in a field of the settings, such as a gap, ended yabai+
- **The command for the terminal**, where its folder needs a password: an application in a folder with a quote in its name could not be linked, another program with that name was replaced, and an error was not shown
- **`--load-rfs`** only takes a process that belongs to the user in every respect, and checks that again once it has hold of it. One that runs as root and only acts as the user for a while was accepted before
- **Commands of root**: `--load-sa` and `--uninstall-sa` ran `chmod`, `codesign` and `rm` from the `PATH` of the user, so a program with one of these names could become root. They now use the ones of macOS
- **Applications that were never noticed**: windows of an application that shows up in the Dock only while it runs already were missed at times, as macOS did not tell that it was done launching. yabai+ now asks a few times
