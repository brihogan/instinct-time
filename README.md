# Instinct Time — Garmin Instinct 3 Solar watchface

Connect IQ watchface for the **Garmin Instinct 3 Solar (45mm / 50mm)**.

The Instinct 3 Solar is a 176×176, 1-bpp monochrome MIP display shaped like a
semi-octagon, with a round sub-display cut into the upper-right corner.

Layout (`source/InstinctView.mc`):
- **Minute bar** — 12 boxes near the vertical middle, left→right, split into 4
  **groups of 3** (an extra `GROUP_GAP` after every 3rd box; the groups read as
  the four quarter-hours). Each box is 5 minutes and fills *by the minute*: the
  whole part of `minutes / 5` is solid and the current box fills left→right by the
  remainder (`:52` → 10 solid + the 11th ~0.4 full). Box positions come from
  `boxX(i)`.
- **Hour bar** — 12 boxes just below, same groups-of-3 spacing. Solid boxes = the
  current 12-hour value (6:30 → 6 solid), no partial fill.
- **Time** — large, centered below the hour bar in `FONT_NUMBER_THAI_HOT` (the
  largest built-in number font). Respects the device 12/24-hour setting (so
  `23:59` in 24h). It sits at y141 — essentially its floor: the 126px `23:59` clips
  the bottom octagon chamfer much lower, so the bars are positioned down toward it
  (rather than the time moving down) to keep padding below the sub-display circle.
- **Sun tick** — a vertical tick on the hour bar marks the *next upcoming* sun
  event (whichever of sunrise/sunset comes first), via NOAA solar math ported
  from the fr955 face (weather observation position with an Orlando fallback).
  It overhangs the boxes by `SUN_EXT` px, kept clear of the minute bar.
- **Stat stack** (top-left, right-aligned at `STAT_RIGHT`): active minutes
  (lightning icon — weekly intensity minutes via `activeMinutesWeek.total`, with
  a moderate+vigorous fallback), then steps (footprints icon), then the date
  (`Mon DD Weekday`). Note: the Connect IQ **simulator doesn't surface active
  minutes** through `getInfo()`, so it shows `0` in the sim but populates on real
  hardware.
- **Temperature** — inside the sub-display circle: the current temp (device
  units) in the upper half, with the day's `low / high` small beneath it. Each
  line is sized at runtime to the largest font that still fits the circle at its
  vertical offset (`pickFontForLine`). No degree symbols, to maximize the digits.

## Build & run

```sh
./build.sh    # monkeyc -> bin/instinct3solar.prg
./run.sh      # opens the Connect IQ simulator and loads the face
```

Both scripts point `JAVA_HOME` at Homebrew `openjdk@17` and the SDK at
`~/Library/Application Support/Garmin/ConnectIQ/Sdks/connectiq-sdk-mac-9.2.0-...`.

## Toolchain notes (set up June 2026)

Shares the SDK 9.2.0, Java 17, Roboto simulator fonts, and the local
`developer_key` with the sibling `../garmin6024` (Forerunner 955) project — see
its README for how those were obtained.

### Instinct 3 Solar device files — two gotchas

The simulator/compiler need device files in
`~/Library/Application Support/Garmin/ConnectIQ/Devices/instinct3solar45mm/`.
Official downloads require a Garmin-account login through the SDK Manager, so the
files were vendored (user-authorized) from the public repo
`mgallesio/granbike-face-builder` (`backend/devices/instinct3solar45mm/`) — the
same source the fr955 files came from. The single `instinct3solar45mm` product
covers both the 45mm and 50mm hardware.

1. **The downloaded `simulator.json` had its font metrics stripped** (each font
   entry held only `filename` + `name`). The simulator needs `"type": "ttf"` and
   a `"size"` per font, or it throws **`Invalid Font Specified`** at runtime —
   for *every* font, including `FONT_LARGE`, not just number fonts. Fix: the font
   filenames were remapped to the installed Roboto TTFs and the full metrics
   (type/size/ascent/descent/...) grafted in from the working fr955 device,
   matched by font name and scaled by 176/260 for the smaller screen. The
   original is preserved at `simulator.json.orig` in the device dir.

2. **The simulator window opened off-screen** (`simulator.ini` had
   `WindowX=-1415`, left over from a disconnected second monitor). Reset
   `WindowX`/`WindowY` in
   `~/Library/Application Support/Garmin/ConnectIQ/simulator.ini` if the window
   is invisible after launch.

To screenshot the running sim, `screencapture` returns black (no Screen
Recording permission); capture the window app `com.garmin.connectiq.simulator`
instead.

## Real-watch install

The Instinct 3 connects over **MTP**, not USB mass storage, so it does NOT mount
under `/Volumes` and you can't just `cp` to it. The libmtp CLI tools
(`mtp-sendfile`, `mtp-connect`) only write to the storage root, not a subfolder.
`bin/instinct3solar.prg` has to land in `GARMIN/Apps/`.

What works: a tiny libmtp program that sends the file to the Apps folder by its
parent object id. Find the id with `mtp-folders` (look for `Garmin > Apps`; it was
`16777221`, storage `0x00020001`), then:

```sh
# one-time: brew install libmtp
clang send.c -I"$(brew --prefix libmtp)/include" -L"$(brew --prefix libmtp)/lib" -lmtp -o send
LANG=en_US.UTF-8 ./send bin/instinct3solar.prg instinct3solar.prg 16777221 0x00020001
```

(`send.c` sets `file->parent_id`/`storage_id` and calls
`LIBMTP_Send_File_From_File`.) Only one MTP session at a time — quit OpenMTP /
Android File Transfer first. Then unplug the watch and pick **Instinct Time** from
the watch-face list. The OpenMTP GUI (drag the `.prg` into `GARMIN/Apps`) is the
fallback if you'd rather not build the helper.
