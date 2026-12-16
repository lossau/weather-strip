# Weather Strip

Hourly weather strip for [Omarchy](https://github.com/omacom/omarchy): condition and temperature rows, scrollable forecast, fixed °C color bands.

**Plugin ID:** `lossau.weather-strip`

## Install

```bash
omarchy plugin add https://github.com/lossau/weather-strip
omarchy plugin enable lossau.weather-strip
omarchy bar put lossau.weather-strip --section center
```

Reload if needed: `omarchy-shell shell reloadPlugins`

## Features

- Open-Meteo, Open-Meteo (MET Norway model), or MET Norway Locationforecast
- Scrollable hourly strip; visible day window (1d–7d)
- Bar icon with current conditions
- In-panel help (`?`) with color legend

## Development

```bash
node --test tests/model.test.js
omarchy plugin validate ~/.config/omarchy/plugins/lossau.weather-strip
```

## License

MIT — see [LICENSE](LICENSE).