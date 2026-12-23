# Changelog

All notable changes to this project will be documented in this file.

This project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

The first release will be 1.0. It continues the idea of [yabai](https://github.com/asmvik/yabai), for macOS 27 and later on Apple Silicon.

### What is in it
- **An application**: `yabai+.app` shows at its first start what macOS has to allow and goes on by itself. It has an icon in the menu bar and a window with all settings, in English and Russian. The command `yabai-plus` in it only sends messages and takes about 2 ms
- **Layouts**: `bsp`, `stack`, `float`, and two new ones. `scroll` is a row of columns that moves with focus or the trackpad, with one or several windows in a column, and `accordion` expands one window and keeps the title bars of the others in view
- **Animations**: windows, columns and spaces move like a spring, on one thread at the refresh rate of the display, without access to Screen Recording
- **Real fullscreen**: a window fills the whole display without a new space
- **Places**: after a restart, windows are in their places again, with order, widths, ratios and zoom, and none of them moves while `yabairc` runs
- **Native tabs** of an application in one tile, with `window_native_tabs on`
- **Sessions**: `space --save-session` and `--load-session` for all spaces, `--save-layout` and `--load-layout` for one
- **Spaces** can be focused with System Integrity Protection turned on
