# Desk radar

Live aircraft around you on a round radar, in two versions:

- **Kindle**: a plugin for [KOReader](https://koreader.rocks), which you must install first on a jailbroken Kindle.
- **Desktop**: a radar page that runs as an installed Claude desktop app.

| Kindle | Desktop |
|---|---|
| ![Kindle radar](images/kindle.png) | ![Desktop radar](images/desktop.png) |

The flights in both pictures are made up.

> **For personal and experimental use only. Not intended for commercial use, and not for navigation.** Provided as is, without warranty. Please read the [disclaimer](DISCLAIMER.md) first.

## Kindle

> **Install KOReader first.** Desk radar is a plugin that runs inside KOReader. It does nothing on a Kindle that doesn't have KOReader.

You need a jailbroken Kindle with a touchscreen, and Wi-Fi. Whether yours can be jailbroken depends on its model and firmware. It has been tried on one Kindle so far. Other models, and other e-readers that run KOReader, may work but are untested.

### Step 1: Install KOReader

1. Jailbreak the Kindle, if it isn't already. This project doesn't cover that.
2. Install KOReader by following its [Kindle guide](https://github.com/koreader/koreader/wiki/Installation-on-Kindle-devices).
3. Open KOReader once to check that it works, then quit it.

### Step 2: Install Desk radar

1. On this page, choose **Code > Download ZIP** and unzip it.
2. Connect the Kindle to your computer by USB.
3. Copy the whole `kindle/deskradar.koplugin` folder into `koreader/plugins` on the Kindle. You should end up with `koreader/plugins/deskradar.koplugin/main.lua`.
4. Eject the Kindle, turn on Wi-Fi and open KOReader.
5. Open the tools menu, then **More tools > Desk radar**.

If there is no `koreader` folder on the Kindle, KOReader isn't installed yet. Go back to step 1.

To remove Desk radar, delete the `deskradar.koplugin` folder.

### Using it

It starts on Delhi at 25 nautical miles and updates every 60 seconds.

- **Closer / Wider** change the range (5, 10, 25, 50 or 100 NM).
- **Place** takes a town, an airport code or `latitude, longitude`. The built-in list covers India and nearby countries; coordinates work anywhere.
- **Update** fetches now. **Close** leaves the radar and lets the Kindle sleep again.

Keep the Kindle on a charger, because the radar stops it from sleeping. It may ignore taps for a few seconds during an update.

| File | What it does |
|---|---|
| `main.lua` | Menu entry, saved settings, place search |
| `deskradar_view.lua` | Drawing, touch, update timer |
| `deskradar_feeds.lua` | Fetches and merges the flight feeds |
| `deskradar_places.lua` | Airports and towns |

Outside India, tap **Place** and type your coordinates.

## Desktop

`desktop/index.html` and `desktop/places.json` are the source of a Claude artifact. Live flights work only when it is installed from the Claude desktop app, because it fetches the feeds with `curl` through that app. Opened anywhere else, it shows simulated traffic. To view that locally:

```
cd desktop && python3 -m http.server
```

## Privacy

There is no account, tracking or analytics. To find nearby aircraft, it sends the flight feeds:

- the coordinates of the place you chose, and the range
- your IP address, as with any website
- on Kindle, KOReader's version and your device model

Use a town instead of your exact coordinates to share less. Your place and settings are stored only on your device. The desktop page also loads its fonts from Google.

## Flight data

No API keys are needed. Positions come from two volunteer networks:

| Feed | Terms, as read in December 2026 | How often it is asked |
|---|---|---|
| [adsb.fi](https://adsb.fi) | [Personal, non-commercial use only](https://github.com/adsbfi/opendata). Must be credited. At most 1 request a second. | Kindle: every 60 seconds. Desktop: every 10 seconds. |
| [adsb.lol](https://www.adsb.lol) | [Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/). At most [500 requests a day](https://www.adsb.lol/docs/open-data/api) without a key. | Every 4 minutes. |

Source: adsb.lol, available under the Open Database License (ODbL) 1.0.

This project does not host, store or resell flight data. Each copy asks the feeds directly, so each user is responsible for following the feeds' current terms, including at work or in a product. Coverage varies. Not for navigation.

**Please do not add these feeds without permission:** OpenSky Network requires a written licence for live products, even non-profit ones, and airplanes.live no longer offers free public access.

Places come from [airportsdata](https://github.com/mborsetti/airportsdata) (MIT) and [GeoNames](https://www.geonames.org) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), shortened and reformatted). Coastlines come from [Natural Earth](https://www.naturalearthdata.com) (public domain) through [world-atlas](https://github.com/topojson/world-atlas) (ISC). See [THIRD_PARTY.md](THIRD_PARTY.md).

If you run one of these services and want something changed, please open an issue.

## Licence

The code is under [AGPL-3.0](LICENSE), the licence KOReader uses. The place data keeps its own licences, listed above. The [disclaimer](DISCLAIMER.md) explains what the project is and is not meant for.
