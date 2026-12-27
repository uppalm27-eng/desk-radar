# Desk radar

Live aircraft around you on a round radar, in two versions:

- **Kindle**: a KOReader plugin for a jailbroken Kindle. Works by itself over Wi-Fi.
- **Desktop**: a radar page that runs as an installed Claude desktop app.

| Kindle | Desktop |
|---|---|
| ![Kindle radar](images/kindle.png) | ![Desktop radar](images/desktop.png) |

The flights in both pictures are made up.

## Kindle

1. Copy `kindle/deskradar.koplugin` into `koreader/plugins` on the Kindle.
2. Turn on Wi-Fi and restart KOReader.
3. Open the tools menu, then **More tools > Desk radar**.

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

Status: tested with KOReader's graphics code and made-up feed answers. Not yet confirmed on a real Kindle.

## Desktop

`desktop/index.html` and `desktop/places.json` are the source of a Claude artifact. Live flights work only when it is installed from the Claude desktop app, because it fetches the feeds with `curl` through that app. Opened anywhere else, it shows simulated traffic. To view that locally:

```
cd desktop && python3 -m http.server
```

## Flight data

No API keys are needed. Positions come from [adsb.fi](https://adsb.fi), [adsb.lol](https://adsb.lol), [airplanes.live](https://airplanes.live) and [OpenSky Network](https://opensky-network.org), and are merged by aircraft address. OpenSky is asked less often because it limits daily requests.

These are volunteer networks, so coverage varies. Check each one's terms: adsb.fi, for example, allows personal, non-commercial use only. Not for navigation.

Places come from [airportsdata](https://github.com/mborsetti/airportsdata) and [GeoNames](https://www.geonames.org) (CC BY 4.0). Coastlines come from [Natural Earth](https://www.naturalearthdata.com).
