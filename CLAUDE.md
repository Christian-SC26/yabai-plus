# yabai+

Tiling window manager for macOS 27+ on Apple Silicon. Public repo `Christian-SC26/yabai-plus`, branch `master`. The name is a
working title.

Keep the sections "Where this is going" and "State" up to date when something in them changes.

## Where this is going

Decided:
- Only the current system: macOS 27+, arm64. Code for anything older goes.
- Has its own names for the command, config, service, sockets, logs and scripting addition.
- The syntax of the commands and of `yabairc` stays as it is.
- It is presented as a continuation of the idea of yabai by Åsmund Vikane: once in the README, the manual and the license.
- All animations are one system: one animator thread in the Dock (`src/osax/animator.m`), one spring (`src/osax/spring.h`),
  real windows wherever possible, no Screen Recording access.
- One application, one process: `yabai+.app`. The menu bar icon and the settings window (`app/`, Swift) are linked into its
  binary `yabai+` and run on the main thread. Beside it is `yabai-plus` (`src/client.c`), the command: it sends messages, and
  hands everything else to `yabai+`. It must not link any framework, or each key binding waits for it.
- The app never writes to `yabairc`. Its changes go to `settings` beside it, which is applied after it, and its key
  bindings to `keys`. Those are off until somebody turns them on.

Next, proposed but not started or confirmed:
- Rules for applications as a table in the settings window.
- First release 1.0: the version number (`src/yabai.c` still says 7.13.0) and a first run of `scripts/release.sh`, which has
  not been tried since it notarizes the application. The workflow writes the cask in the Homebrew tap, also untried, and needs
  the secret `HOMEBREW_TAP_DEPLOY_KEY`, which is not there yet.
- A new name and icon. The user will choose both, the grey icon only fills in until then (`assets/icon/icon.svg`, `make icon`). Then everything is renamed at once, from `src/names.h` on.

Tags, releases and pull requests only when the user asks for them.

## State (2026-12-23)

Done: cleanup, renaming, slides of `scroll` and `accordion`, space slide and fade, `window_animation_duration`, windows
that change their size in `scroll` and `accordion` (all animated in the Dock, with their content at its own size), remembered places of windows, and columns
of `scroll` that are an accordion (`window --toggle column-accordion`), the menu and the settings window, and `yabai+.app`
with windows for the first start (access, then the choice of a layout) and an example of `scroll`, and key bindings of its own. The whole code was
searched for bugs and dead code. `CHANGELOG.md` was started anew for 1.0. What was changed and fixed before that, in
detail, is in the one of commit `eb3c82d`, Unreleased.

Known gaps:
- Beside a second display, windows of `scroll` and `accordion` still change their size without the animation
  (`can_show_resizes` in `view_flush_linear`). Animations have not been tried on two displays.
- After a restart, windows go back to their places (`struct window_place` and the trees of `bsp`, `places.json`), but a stack
  within the row of `scroll` does not, and a window that was made to float by hand is tiled again.

## Working on it

- Build with `make`, without `-j`: one rule generates three files. Then `make -C tests`, never two test runs at once.
- A new test runs only with an entry in the list in `tests/src/tests.m`.
- A new setting in `src/message.c` needs an entry in `app/SettingsSection+Groups.swift`, with its texts in English and Russian.
- The Swift part has to build with the command line tools alone: no `@State`, `@Entry` or `#Preview`, whose macros only come
  with Xcode. It never waits for the daemon on the main thread, which the daemon can be waiting for.
- Any change in `src/osax` needs a higher `OSAX_VERSION` in `src/osax/common.h` (CI checks it). That is why a comment in
  `names.h` still has its old wording: change it along with the next one.
- Install: `make install && make sign`, `ditto "bin/yabai+.app" "/Applications/yabai+.app.new"`, move the old one away and the
  new one in its place (macOS kills a signed binary that was overwritten in place, code 137), then
  `yabai-plus --restart-service`. `/opt/homebrew/bin/yabai-plus` is a link into the application, and the rule in sudoers has
  its path. After a change of `OSAX_VERSION`, `sudo -n yabai-plus --load-sa` before the restart, and a second time once the
  Dock is back: the first one only installs it. This restarts the Dock.
- The permission belongs to the bundle and its signature. To try the first start, build a copy with another name and identifier
  in `src/names.h` and `assets/Info.plist`: it has its own service, sockets and permission.
- Only one of yabai and yabai+ may run at a time.

## Things that cost time

- yabai+ leaves its own windows alone. The example (`app/Example.swift`) is therefore a second instance, `yabai+ --example`.
- `NSRunningApplication` can keep the values from the launch for good, without a notification (2 of 12 starts). Ask a new one,
  and only act on a notification that it confirms: subscribing again notifies at once, which made an endless loop.
- Mission Control belongs to the program WindowManager since macOS 27, not to the Dock. Its buttons can add and remove spaces
  with System Integrity Protection turned on (`app/MissionControl.swift`).
- macOS has the arrow keys with ⌃, ⌃⇧ and ⌃⌥⇧ for itself, and never passes them on to a hot key (`HotKeys.ofSystem`). A key
  press that is made up for a test needs the flags `fn` and `numericPad` for arrows, or no hot key gets it.
- Never set a transform on a real window. When the Dock dies the window server takes it back, and the window is drawn far from
  its place. Only pictures of windows get a mesh (`picture_place`), which never scales what is in them. The window is hidden
  with an empty global clip shape in the meantime, which the window server takes back by itself when the Dock dies.
- `SLSHWCaptureWindowList` gives an empty picture of a window with system alpha 0, and without bit 15 only the part that is on
  the display. Drawn into the whole frame, that part is stretched.
- `SLSGetWindowOpacity` calls every window opaque, so a few pixels of the picture tell (`image_opacity`). A browser has its
  new size 50 to 100 ms before it draws the page for it, and the new part has one color until then (`image_has_empty_part`).
- Windows of the Dock are above all others of their level. A picture covers more than its window did, hence `window_cover`.
  Pictures fade out from the lowest to the highest, or the next picture shows through instead of the window.
- Applications bring back a window that is off the display, or whose title bar is below it. 1 pt at a side edge is enough for
  it to stay (`view_scroll_hide_from_gaps`). Putting a window where its application does not leave it makes an endless loop.
- launchd starts the service again only 10 seconds after its last start. Restarted sooner, it is gone for the rest of that time,
  which looks like a crash.
- `ts_buf` grows in place, so only the last one allocated can grow. Two that are filled in turns overwrite each other.
- `SO_NOSIGPIPE` can not be set on a socket whose client is gone already. Answers from the Dock need `MSG_NOSIGNAL`.
- Window server calls behave differently in the Dock than in a test program. Try them through the socket of the payload, on
  throwaway windows, and compare the transform of every window with its bounds afterwards.
