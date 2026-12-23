# yabai+

Tiling window manager for macOS 27+ on Apple Silicon. Split off the fork `/Users/main/yabai` (`Christian-SC26/yabai`) on
2026-12-22 and a project of its own since. Public repo `Christian-SC26/yabai-plus`, branch `master`.

Keep the sections "Where this is going" and "State" up to date when something in them changes.

## Where this is going

Decided:
- Only the current system: macOS 27+, arm64. Code for anything older goes.
- Can be installed beside yabai: own names for the command, config, service, sockets, logs and scripting addition.
- Commands and config format stay those of yabai.
- All animations are one system: one animator thread in the Dock (`src/osax/animator.m`), one spring (`src/osax/spring.h`),
  real windows wherever possible, no Screen Recording access.
- One application, one process: the menu bar icon and the settings window (`app/`, Swift) are linked into the `yabai-plus` binary
  and run on its main thread. No second app, no helper.
- The app never writes to `yabairc`. Its changes go to `settings` beside it, which is applied after it.
- The fork stays for bug fixes. A bug that exists in both is fixed in both.

Next, proposed but not started or confirmed:
- A real `yabai+.app` with the same binary in it: a first start that explains the permissions, and start at login. The bundle
  needs a new permission that only the user can give, so switch together with them.
- Rules for applications as a table in the settings window.
- First release: `scripts/install.sh` (version and hash are still those of the fork), `scripts/release.sh`, the Homebrew
  workflow, and a version number (`src/yabai.c` still says 7.13.0).

Tags, releases and pull requests only when the user asks for them.

## State (2026-12-23)

Done: cleanup, renaming, slides of `scroll` and `accordion`, space slide and fade, `window_animation_duration`, windows
that change their size in `scroll` and `accordion` (all animated in the Dock), remembered places of windows, and columns of
`scroll` that are an accordion (`window --toggle column-accordion`), the menu and the settings window. Fixes of the fork are merged up to its v7.14.0. The
whole code was searched for bugs and dead code. `CHANGELOG.md`, Unreleased, has the details.

Known gaps:
- Beside a second display, windows of `scroll` and `accordion` still change their size without the animation
  (`can_show_resizes` in `view_flush_linear`). Animations have not been tried on two displays.
- After a restart, windows of `scroll` go back to their places (`struct window_place`, `places.json`), but a zoom, a stack
  within the row and the tree of `bsp` do not.
- Windows of programs without a bundle are missed at times when they start (a race with their activation policy, also in the fork).
- In the fork, a window that grows in `scroll` still jumps over others first. The fix needs the animator of yabai+.
- The fixes of the audit that the fork needs too are on its local branch `fixes-from-yabai-plus` (built and tested, neither merged
  nor pushed). Once they are on its `master`, merge it here with `-s ours`: they come from here.

## Working on it

- Build with `make`, without `-j`: one rule generates three files. Then `make -C tests`, never two test runs at once.
- A new setting in `src/message.c` needs an entry in `app/SettingsSection+Groups.swift`, with its texts in English and Russian.
- The Swift part has to build with the command line tools alone: no `@State`, `@Entry` or `#Preview`, whose macros only come
  with Xcode. It never waits for the daemon on the main thread, which the daemon can be waiting for.
- Any change in `src/osax` needs a higher `OSAX_VERSION` in `src/osax/common.h` (CI checks it), and the version in the
  changelog entry changes with it.
- Install: `make install && make sign`, copy `bin/yabai-plus` to `/opt/homebrew/bin/` under another name and rename it (macOS
  kills a signed binary that was overwritten in place, code 137), `sudo -n yabai-plus --load-sa`,
  then `yabai-plus --restart-service`. After a change of `OSAX_VERSION`, run `--load-sa` a second time once the Dock is back:
  the first one only installs it. This restarts the Dock.
- Only one of yabai and yabai+ may run at a time.
- Fixes from the fork: `git fetch --no-tags /Users/main/yabai master && git merge --no-ff FETCH_HEAD`. To the fork: fetch
  this repo there and cherry-pick. The fork moves windows from the daemon, so code for slides has to be adapted.
- Other sessions work in the fork as well. Look at `git status` there before touching it.

## Things that cost time

- Never set a transform on a real window. When the Dock dies the window server takes it back, and the window is drawn far from
  its place. Only pictures of windows are scaled; the window is hidden with system alpha 0 in the meantime.
- Windows of the Dock are above all others of their level. A picture covers more than its window did, hence `window_cover`.
  Pictures fade out from the lowest to the highest, or the next picture shows through instead of the window.
- Applications bring back a window that is off the display, or whose title bar is below it. 1 pt at a side edge is enough for
  it to stay (`view_scroll_hide_from_gaps`). Putting a window where its application does not leave it makes an endless loop.
- `ts_buf` grows in place, so only the last one allocated can grow. Two that are filled in turns overwrite each other.
- `SO_NOSIGPIPE` can not be set on a socket whose client is gone already. Answers from the Dock need `MSG_NOSIGNAL`.
- Window server calls behave differently in the Dock than in a test program. Try them through the socket of the payload, on
  throwaway windows, and compare the transform of every window with its bounds afterwards.
