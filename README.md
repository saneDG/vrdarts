# Frame Darts

Solo VR darts for the Steam Frame and PC VR, in a tavern hall under the night sky. You throw, the regulars cheer, and the
game keeps score.
Made with Godot 4.7.2 and OpenXR.

![The board from the line](docs/throwing.jpg)

## Play

1. On the headset, turn on **Settings > System > Developer Mode**.
2. Switch to Desktop Mode and download
   [frame-darts-steam-frame.tar.gz](https://github.com/saneDG/vrdarts/releases/latest/download/frame-darts-steam-frame.tar.gz).
3. Extract it, double-click `install.py` and choose **Execute**.
4. Back in the headset, open your Steam library, **Non-Steam**, and start **Frame Darts**.

If the installer can't reach Steam, use Valve's SteamOS Devkit Client from your PC instead: pair the
headset, choose **Title Upload**, pick the extracted folder, set the start command to `./launch.sh`
and the runtime to Steam Linux Runtime ARM64.

## Play from a Windows PC

The PC draws the game and streams it to the headset, so it can be sharper than on the headset alone.

1. Install Steam and SteamVR on the PC, and sign in to the same Steam account as on the headset.
2. Plug the headset's wireless adapter into the PC, preferably into a USB 3 port. Start SteamVR, let it
   install the driver, and type the code it shows into the headset. This is only needed once.
3. Download and extract
   [frame-darts-windows.zip](https://github.com/saneDG/vrdarts/releases/latest/download/frame-darts-windows.zip).
4. In the headset's Steam menu, press the name of your PC. SteamVR starts there and the headset connects.
5. Start `FrameDarts.exe` on the PC. Windows may warn about an unknown publisher, because the game isn't signed.

If the game opens as a flat window, close it and check in SteamVR that it is the active OpenXR runtime
(Settings > OpenXR), then start the game again while the headset is connected.

## Controls

| | Steam Frame, right | Steam Frame, left | Other controllers |
| --- | --- | --- | --- |
| Take a dart | Hold trigger or grip at your other hand | Same | Same |
| Throw | Throw and let go | Same | Same |
| Undo a dart | A or X | D-pad down or left | Lower face button |
| Menu | B, Y or Menu | D-pad up, right or View | Upper face button |
| Back to the line | Press the stick | Press the stick | Press the stick |
| Step around | Stick | Stick | Stick |

Your other hand holds the darts for the visit; it needs no button. Choose the throwing hand in the menu, or
have each dart appear by itself with **Next dart: Automatic**. Without a headset the game runs in a window: click to
throw, `U` to undo, `Esc` for the menu.

## Games

501, 301, Cricket, Around the Clock, High Score and Practice. 501 and 301 show a suggested finish and can
end on a double or on anything.

## The hall

A radio stands on a barrel to the right of the line. Touch its keys to change the track or turn it off, or pull
the trigger next to them. Hold the trigger on the knob and turn your hand for the volume. The menu has
settings for **Radio** and **Tavern** sounds too. The regulars watch your darts and have opinions about them.

## How a throw works

- The first start asks for five warm-up throws at the bull. From those it learns your speed and
  angle, separately for each hand. Repeat it any time with **Tune my throw**.
- You always let go of a trigger slightly late. The launch is therefore read from the moment your hand
  was accelerating hardest towards the board, not from the moment the trigger opened
  (`scripts/throw_model.gd`).
- After that the dart flies under normal gravity, and its path is exact at any frame rate.
- **Flight** sets how fast the dart travels and how high it arcs. **Dart up or down** and **Dart in or out**
  turn the dart in your hand. None of these changes where you hit, so there's no need to tune again.
- **Picture** draws at 1728, 2160 or 2700 pixels across per eye. The game never lowers it by itself. The menu shows what is really being drawn.
- **Drawing** should stay on *Safe*. *Fast* and *Foveated* are experiments; foveation showed green flashes on a
  real Steam Frame.
- **Aiming** is on *Fun* at first. Hold the trigger and point at the board until the ring turns green. The ring
  keeps following you smoothly until you draw back, and letting go of the trigger frees it. After that the
  throw decides: one that is good for you lands by the ring, and a sloppy one goes off in the direction you
  threw it. The game learns what is usual for you. The dart itself keeps facing the target while the
  controller tips. *Real*, *Light* and *Strong* go by the movement of your hand
  instead, with none, a little or a lot of help.

## Updates

The game looks for a newer release when it starts and when you open the menu. If there is one, the menu shows **Update to ...**.
One press downloads it, checks it and restarts the game. Settings and throw tuning are kept.

To release a new version, push your changes to `main`. Then either open
[a new release](https://github.com/saneDG/vrdarts/releases/new), type a new tag such as `v1.3.0` and
press **Publish release**, or push the tag yourself:

```sh
git tag v1.3.0
git push origin v1.3.0
```

GitHub then tests, builds and publishes it (`.github/workflows/release.yml`), and games offer it as
soon as that has finished. If a test fails, no game files are published. The version comes from the tag, so there is
no number to change in the code.

## Work on it

Open the folder in Godot 4.7.2. To test and export everything:

```sh
tools/build.sh 1.2.0      # needs Godot's 4.7.2 export templates, zip and tar
```

| Path | What it is |
| --- | --- |
| `scripts/main.gd` | Game flow |
| `scripts/throw_model.gd` | Hand movement to dart launch, and tuning |
| `scripts/match_rules.gd` | Rules, scoring, undo, finishes |
| `scripts/xr_rig.gd` | Headset, controllers, mouse fallback |
| `scripts/pub.gd`, `dart.gd`, `shaders/` | Room, board and darts |
| `tools/make_action_map.gd` | Controller bindings |
| `tools/make_assets.py`, `make_sfx.py`, `make_music.py` | Make every texture, sound and piece of music |
| `scripts/updater.gd` | Updates from inside the game |
| `scripts/split_pass.gd` | Needed for speed and foveation on the Steam Frame with Godot 4.7.2 |
| `scripts/aimer.gd` | Fun aiming |
| `scripts/crowd.gd`, `sparks.gd` | The regulars, sparks and fireworks |
| `scripts/radio.gd`, `ambience.gd` | The radio, and the sounds of the hall |
| `tools/import_audio.py` | Prepares the licensed music and hall sounds |
| `tools/import_kaykit.py` | Copies and slims the KayKit models |
| `tests/` | Rules, full games, simulated controllers, pictures |

On the headset the log is `~/.local/state/frame-darts/godot.log`.

The characters and props are from the KayKit packs by [Kay Lousberg](https://www.kaylousberg.com), CC0. Music and hall sounds are
listed with their licences in [CREDITS.txt](assets/music/CREDITS.txt). The font is
Barlow Condensed, under the licence in `assets/fonts/OFL.txt`. Godot Engine is MIT licensed.
