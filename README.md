# Frame Darts

Solo VR darts for Steam Frame and PC VR. You throw, the game keeps score.
Made with Godot 4.7.2 and OpenXR.

![The board from the line](docs/throwing.jpg)

## Play on the Steam Frame (no PC needed)

1. On the headset, turn on **Settings > System > Developer Mode**.
2. Switch to Desktop Mode and download
   [frame-darts-1.0.0-steam-frame.tar.gz](https://github.com/saneDG/vrdarts/raw/builds/frame-darts-1.0.0-steam-frame.tar.gz). The repo is private, so sign in to GitHub first.
3. Extract it, double-click `install.py` and choose **Execute**.
4. Back in the headset, open your Steam library, **Non-Steam**, and start **Frame Darts**.

If the installer can't reach Steam, use Valve's SteamOS Devkit Client from your PC instead: pair the
headset, choose **Title Upload**, pick the extracted folder, set the start command to `./launch.sh`
and the runtime to Steam Linux Runtime ARM64.

## Play from a PC

1. Download and extract
   [frame-darts-1.0.0-windows.zip](https://github.com/saneDG/vrdarts/raw/builds/frame-darts-1.0.0-windows.zip).
2. Connect the headset to the PC so SteamVR is running.
3. Run `FrameDarts.exe`. Windows may warn about an unknown publisher, because the build isn't signed.

If it opens as a flat window, SteamVR isn't the active OpenXR runtime. Set it in SteamVR under
**Settings > OpenXR**, then start the game again.

## Controls

| | Steam Frame, right | Steam Frame, left | Other controllers |
| --- | --- | --- | --- |
| Throw | Hold trigger or grip, let go | Same | Same |
| Undo a dart | A or X | D-pad down or left | Lower face button |
| Menu | B, Y or Menu | D-pad up, right or View | Upper face button |
| Back to the line | Press the stick | Press the stick | Press the stick |
| Step around | Stick | Stick | Stick |

The dart goes to whichever hand squeezes. Without a headset the game runs in a window: click to
throw, `U` to undo, `Esc` for the menu.

## Games

501, 301, Cricket, Around the Clock, High Score and Practice. 501 and 301 show a suggested finish and can
end on a double or on anything.

## How a throw works

- The first start asks for five warm-up throws at the bull. From those it learns your speed and
  angle, separately for each hand. Repeat it any time with **Tune my throw**.
- You always let go of a trigger slightly late. The launch is therefore read from the moment your hand
  was accelerating hardest towards the board, not from the moment the trigger opened
  (`scripts/throw_model.gd`).
- After that the dart flies under normal gravity, and its path is exact at any frame rate.
- **Aim assist** evens out your speed and nudges near misses. *Off* does neither.

## Work on it

Open the folder in Godot 4.7.2. To test and export everything:

```sh
tools/build.sh 1.0.0      # needs Godot's 4.7.2 export templates, zip and tar
```

| Path | What it is |
| --- | --- |
| `scripts/main.gd` | Game flow |
| `scripts/throw_model.gd` | Hand movement to dart launch, and tuning |
| `scripts/match_rules.gd` | Rules, scoring, undo, finishes |
| `scripts/xr_rig.gd` | Headset, controllers, mouse fallback |
| `scripts/pub.gd`, `dart.gd`, `shaders/` | Room, board and darts |
| `tools/make_action_map.gd` | Controller bindings |
| `tools/make_assets.py` | Makes every texture and sound |
| `builds` branch | The ready-made downloads |
| `tests/` | Rules, full games, simulated controllers, pictures |

On the headset the log is `~/.local/state/frame-darts/godot.log`.

The font is Barlow Condensed, under the licence in `assets/fonts/OFL.txt`. Godot Engine is MIT licensed.
