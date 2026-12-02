<p align="center"><img src="docs/logo.png" width="128" alt="Intuis Widget"></p>

# Intuis Widget

**English** | [Français](README.fr.md)

Control your **Intuis Connect** radiators (formerly Muller Intuitiv) straight from your Mac desktop: temperature of each room, setpoint adjustment, weekly schedule and modes, without opening the mobile app.

> Personal, **unofficial** project. It is not affiliated with Intuis, Muller or Netatmo. It is meant to be used with **your own** Intuis Connect account.

## What it does

Two tabs at the top of the widget (the interface itself is in French):

**Now** (*Actuellement*)
- One vertical slider per room, from blue (cold, bottom) to red (hot, top), in translucent glass.
- Measured temperature in large type, setpoint in color, heating and open-window indicators.
- A small white mark on the slider shows the measured temperature.
- Values are rounded to 0.5 °C, from 10 °C to 25 °C.
- **Reset** button: clears every manually set value, rooms go back to the schedule.
- Outdoor temperature and a refresh button.

**Schedule** (*Planning*)
- Your weekly schedule: one 24-hour bar per day (Monday on top), colored by zone (Night, Comfort, Away… shown in French: *Nuit*, *Comfort*, *Absent*), with a white line for the current time.
- Legend of the zones used in the schedule. One click applies a zone to all rooms.
- Modes: **Schedule** (*Planning*), **Weekend** and **Frost protection** (*Hors-gel*).
- **Weekend**: turns the heating off for the weekends you are away, then restores it as it was (see below).

## Two ways to display it

| | Desktop panel | macOS widget |
|---|---|---|
| What it is | borderless window on the wallpaper, launched by the app (menu bar icon) | real WidgetKit widget, in the widget gallery |
| Setting the temperature | **drag the slider** | click at the desired height |
| Updates | instant | handled by macOS (a few minutes) |
| Content | identical | identical |

Why two versions? macOS only allows clicks in a widget, not dragging. The desktop panel works around this limit by showing the same view in a regular window, at wallpaper level.

The panel has a **pin** at its top right: locked (default), dragging a slider never moves the panel; unlocked, you can move it by dragging its background.

The thermometer icon in the menu bar lets you show or hide the panel, keep it above other windows, lock its position, pick the color palette (*Vif*, *Néon*, *Blanc chaud*, *Sunset*), refresh the data and launch the app at login.

## Installation

Requirements: macOS 14 or later, Xcode, [Homebrew](https://brew.sh) and an Intuis Connect account.

```bash
brew install xcodegen
git clone https://github.com/IlianHG-i/Widget-Intuis.git
cd Widget-Intuis
cp .env.example .env      # then fill in .env (see below)
./scripts/install.sh
```

`install.sh` builds the app, installs it in `~/Applications`, registers it with macOS and checks that the widget reloads.

Then:
1. The thermometer icon appears in the menu bar: the panel is shown on the desktop.
2. For the real widget: right-click the wallpaper, **Edit Widgets**, search for **Intuis**, add the medium size.

### Configuration (`.env`)

| Variable | Purpose |
|---|---|
| `INTUIS_USERNAME` | email of your Intuis Connect account |
| `INTUIS_PASSWORD` | account password |
| `INTUIS_CLIENT_ID` | client id of the official Intuis Connect app |
| `INTUIS_CLIENT_SECRET` | client secret of the official app |
| `INTUIS_BASE_URL` | `https://app.muller-intuitiv.net` |
| `INTUIS_SCOPE` | `read_muller write_muller` |

The client id and secret are those of the official mobile app: they are not provided in this repository. Community integrations (for example for Home Assistant) explain how to find them.

> ⚠️ **Security.** Your credentials are read from `.env` **at build time** and embedded in the app (file `Shared/Config.generated.swift`, ignored by git). **Never** share the built app, and never commit `.env`.

## Statistics

The app records the state of every room in a CSV file (one row per room, at most every 5 minutes, or as soon as a setpoint or mode changes). Menu bar → **Statistiques…** opens charts over 1 h / 24 h / 7 days / 30 days: temperatures (measured, setpoint, outdoor), modes per room (schedule zone, manual, away, frost protection) and estimated heating time per day.

- File: `~/Library/Containers/com.ilianhg.intuis/Data/Library/Application Support/Intuis/history.csv`
- Columns: `timestamp,room_id,room,measured,setpoint,room_mode,heating,open_window,home_mode,zone,outdoor`
- Recorded by the app only (not the WidgetKit widget), so keep the app running. Heating time is an estimate (setpoint above measured temperature). Electricity consumption is not estimated: it is read live from the Intuis account (kWh per room, peak and off-peak hours) and shown in the **Consommation** charts, the same values as the official app.

## Weekend mode

The **Weekend** button has three states, one per click:

1. **Saturday evening**: no heating from Saturday 7:30 pm to Sunday 7:30 pm.
2. **Friday evening too**: no heating from Friday 7:30 pm to Sunday 7:30 pm.
3. **Back** to the original schedule.

It **edits your real Intuis schedule** (it replaces the time slots in that window with the "Away" zone, *Absent*), then restores the exact original slots on the third click. To keep this safe:
- the original slots are saved before any change;
- after every write, the app reads the schedule back and cancels if the result does not match;
- if the backup is missing, the restore falls back to the Friday slots.

If you edit your schedule in the Intuis app while a weekend is switched off, only the slots in that window are restored; the rest of your schedule is kept.

## How it works

The app talks to the Intuis cloud API (Netatmo Energy family) with the user's own account:

- login: `POST /oauth2/token` (OAuth2, password grant);
- reading: `/api/homesdata` (structure, schedule) and `/api/homestatus` (temperature, setpoint);
- setpoints and back to schedule: `/api/setstate`;
- global mode: `/api/setthermmode`;
- weekly schedule: `/api/synchomeschedule`.

Electricity consumption is **not** available through this API (energy measurements are refused or empty).

## Known limitations

- No real dragging in the macOS widget (a WidgetKit limit): you have to click. The desktop panel does support dragging.
- The app is only signed locally (ad hoc signature, no developer account): no data sharing between the app and the widget, hence the credentials built into the binary.
- A single home, the selected heating schedule, adjustment range from 10 to 25 °C.
- The widget only refreshes at the pace decided by macOS.

## Development

```
App/        application (menu bar, desktop panel with draggable sliders)
Widget/     WidgetKit extension and shared SwiftUI views (sliders, schedule, theme)
Shared/     API client, models, actions, Weekend mode, local storage
scripts/    build.sh, dev.sh, install.sh, gen_config.py, probe.py
project.yml Xcode project description (XcodeGen)
```

| Command | Effect |
|---|---|
| `./scripts/dev.sh` | builds and relaunches **only the app** (the panel): fast development loop |
| `./scripts/install.sh` | builds, installs and updates the macOS widget |
| `python3 scripts/probe.py` | tests the connection and lists the rooms, without changing anything |

Rules to follow to update the macOS widget without breaking it:
- do not change the `kind` (`IntuisMediumWidget`) or the supported sizes unless necessary: macOS keeps ghost instances that make reloads fail;
- every build gets a unique version number, otherwise macOS keeps the old widget description;
- do not restart the widget service right after installing: `install.sh` checks in the macOS logs that the reload succeeded, and only restarts processes on failure.

Branches: `feat/…`, `fix/…`, `chore/…`, `docs/…`; short commits in [Conventional Commits](https://www.conventionalcommits.org/) format.

## Credits

How the API works was understood by reading the code of the community integration [jerome-gr/intuis](https://github.com/jerome-gr/intuis) for Home Assistant, then verified on a real account. No code was reused from it.

## License

[MIT](LICENSE). The software is provided as is, without warranty: it changes your heating settings and your Intuis schedule, use it at your own risk.
