# Changelog

All notable changes to saytime-weather-rb are documented here.

## [Unreleased]

## [0.0.37] - 2026-12-24

### Changed
- **Weather is now spoken by asl3-tts instead of prerecorded sound files.** `saytime.rb` builds one sentence (condition, temperature, then any `announce_*` fields), renders it with `asl-tts -f … -F ulaw`, and plays it after the time announcement. The time still uses Asterisk's stock sounds.
- **`asl3-tts` is now a package dependency.** If `asl-tts` is missing or fails, `saytime.rb` reports the error and exits non-zero (use `--no-weather` for time only).
- `weather.rb` writes the condition as text (`condition.txt`) instead of assembling `condition.ulaw`.

### Added
- Optional `weather.ini` keys `tts_voice` and `tts_length_scale`; `ASL_TTS_BIN` environment variable.
- `test/weather_speech_test.rb` (sentence text and `asl-tts` rendering against a fake binary).

### Removed
- The packaged `sounds/` weather files (installed to `/usr/share/asterisk/sounds/en/wx/`) and `scripts/generate_wx_extra_sounds.sh`.
- `custom_sound_dir` no longer affects weather (it still applies to time sounds).

### Notes
- Rendering takes a few seconds (about 10–15 s on a small ARM board), so announcements start later than before.

## [0.0.36] - 2026-11-23

### Security
- **Saved announcement (`-s 1` / `-s 2`)**: `/tmp/current-time.ulaw` is written via a unique temp file and `rename`, so a symlink planted at that path is replaced instead of followed (closes the window between legacy cleanup and the write where a root cron run could be redirected to overwrite another file).
- **Per-run scratch folder**: scratch files (`temperature`, `condition.ulaw`, `timezone`, `weather_extras.json`, combined audio) live in a freshly created `saytime-run-*` folder instead of predictable `/tmp` names; the folder is removed after each run.
- **HTTP**: redirects from HTTPS to HTTP are refused.

### Changed
- **Caches moved to `/var/cache/saytime-weather-rb`** (created by `postinst`, owned by `asterisk`, removed on purge). Root cron and asterisk DTMF runs can now both update geocode, timezone, airport, and GPS caches; cache writes use unique temp names so concurrent runs do not corrupt each other. Override with `SAYTIME_CACHE_DIR`. Old `/tmp/saytime-*` cache files are cleaned up on upgrade.
- **HTTP retries**: redirects are followed inside a single attempt (no nested retry loops); `Retry-After` on 429 responses is honored (capped at 10 s).
- **GPS**: one `gps_timeout_seconds` budget now covers gpsd host resolution, every connect attempt (IPv4/IPv6 addresses no longer each get the full timeout), and the reads; gpsd reads use socket deadlines instead of `Timeout.timeout`; the `gpspipe` fallback is stopped at `gps_timeout_seconds` instead of possibly hanging; `which` is no longer spawned.
- **Time zone lookup** no longer spawns `date(1)`; unknown zone names fall back to system local time instead of silently using UTC.
- **Help text** for `weather.rb` and `saytime.rb` is generated from the option definitions.
- Text (`show_*`) and audio (`announce_*`) optional fields share one set of unit/threshold helpers (`WeatherValues`).

### Fixed
- **`weather.rb <location> v`** display-only mode now works when run by path (e.g. `/usr/sbin/weather.rb`); previously it still wrote sound scratch files.
- **`saytime.rb --weather-subprocess`** now finds the files written by `weather.rb` (it failed with "Temperature file not found").
- **`-mplayback` / `-mlocalplay`** are no longer split into single-letter flags.
- No playback delay after a failed Asterisk playback command.
- `make test` syntax-checks every Ruby file (previously skipped `weather_audio.rb`); test runner prints its assertion count.
- Tests no longer use Ruby 3-only endless method syntax (Ruby 2.7 is supported).
- Every library file requires what it uses, so each test file runs on its own (`make test-standalone`); previously eight failed outside `test/all.rb`.
- Tests use a temporary cache folder and no longer delete or write the real GPS and geocode caches.

### CI
- Tests run on Ruby 2.7, 3.1, and 3.3; the `.deb` is built and checked with `lintian` on every push.
- Release notes contain only the released version's `CHANGELOG.md` section; a missing or blank section falls back to the `debian/changelog` entry.
- Each test file is also run on its own; workflows default to read-only `GITHUB_TOKEN` permissions.
- `debian/copyright` references `/usr/share/common-licenses/GPL-3` (lintian error).

## [0.0.35] - 2026-09-27

### Added
- **`announce_*` weather.ini options** (default `NO`): separate radio audio from text `show_*` fields — humidity, feels-like, dewpoint, wind, pressure, precipitation, UV, visibility.
- Providers fetch supplemental data when either `show_*` or `announce_*` is enabled for a field.

## [0.0.34] - 2026-08-22

### Added
- **Voice support for optional weather fields**: when `show_*` options are enabled, radio audio appends humidity, feels-like, dewpoint, wind, pressure, precipitation, UV, and visibility after the main temperature announcement.
- **New wx sound files** (36 phrases + 16 wind directions + units): packaged under `sounds/`; generate on an ASL node with `scripts/generate_wx_extra_sounds.sh` (asl-tts).
- **`WeatherAudio` module**: builds announcement sequences from `weather_extras.json` scratch file; reuses stock `digits/` for numbers.

### Fixed
- **weather_audio_test**: assert `format_number(65)` as `60` + `5` digit paths (CI failure on 0.0.34-1).
- **generate_wx_extra_sounds.sh**: asterisk-owned temp directory instead of world-writable `/tmp`.
- **README**: install example and sound-copy list (`trace.ulaw`).

## [0.0.33] - 2026-08-22

### Added
- **Optional weather display fields** (all default `NO` in `weather.ini`): `show_feels_like`, `show_dewpoint`, `show_uv`, `show_visibility` — text output only, alongside existing `show_precipitation`, `show_wind`, `show_pressure`, and `show_humidity`.
- **Provider support**: feels-like from Open-Meteo, NWS (heat index / wind chill), WeatherAPI, and wttr.in; dewpoint from Open-Meteo, NWS, WeatherAPI, and Met.no; UV and visibility from Open-Meteo and WeatherAPI; visibility from NWS.
- **24-hour time**: clearer military-style announcements (`build_24hour_time_sounds`), hundred only on the hour, README and regression tests.

### Fixed
- **wttr.in**: use actual `temp_F` for temperature; report `FeelsLikeF` separately when `show_feels_like = YES`.
- **Open-Meteo dewpoint**: use API field `dew_point_2m` (not `dewpoint_2m`) in requests and parsing.
- **Visibility display**: show zero visibility (dense fog) instead of omitting it.

## [0.0.31] - 2026-07-11

### Fixed
- **`--sound-dir`**: Weather condition `.ulaw` assembly now uses the custom sound directory’s `wx/` folder (matches time/weather announcement paths).
- **Condition audio**: Removed misleading clear/sunny fallback when no wx file matches the reported condition.
- **Config errors**: Invalid `weather.ini` (e.g. `weatherapi` without a key) raises `ConfigError` instead of `exit` when weather runs in-process from `saytime.rb`.
- **Open-Meteo**: Unmapped WMO weather codes no longer produce a bogus “Unknown” condition; provider rotation continues.
- **`app_rpt cmd` CWD**: `saytime.rb` and `weather.rb` change working directory to `SAYTIME_TMP` (default `/tmp`) at startup.

### Added
- **WeatherAPI HTTP errors**: Distinct messages for 401/403 from WeatherAPI.com.
- **Tests**: `weather_sound_test.rb`, `weather_config_test.rb`; extended numeric/units coverage.

## [0.0.30] - 2026-05-19

### Added
- **WeatherAPI provider**: Set `weather_provider = weatherapi` with `weatherapi_key` (or `WEATHERAPI_KEY`) for worldwide current weather from [WeatherAPI.com](https://www.weatherapi.com/). When WeatherAPI is the configured provider, postal codes and airport codes are looked up directly (no Nominatim geocoding; METAR is skipped for IATA/ICAO). With `weather_provider_random = YES`, WeatherAPI joins the rotation only when a key is present.

### Fixed
- **saytime timezone**: `ENV['TZ']` again overrides location timezone from weather (restores correct UTC announcements when `TZ=UTC` is set with GPS/postal location).

## [0.0.29] - 2026-07-01

### Fixed
- **Root cron vs DTMF**: Scratch files are always cleaned up after default playback (`-s 0`); legacy fixed `/tmp` names (`temperature`, `timezone`, `current-time.ulaw`, etc.) are removed at run start so root-owned leftovers no longer block the `asterisk` user.
- **Save mode (`-s 1` / `-s 2`)**: Output is written to stable `/tmp/current-time.ulaw` and preserved through cleanup; when run as root, file ownership is set to `asterisk` (override with `SAYTIME_FILE_OWNER`).

### Added
- **Tests**: `run_context_test.rb` covers legacy cleanup, scoped scratch removal, and save-mode exceptions.

## [0.0.28] - 2026-05-19

### Fixed
- **Standalone weather.rb**: `weather_entry.rb` now loads `RunContext` and `WeatherNumeric`; fixes `NameError` on `/usr/sbin/weather.rb` (NodeStatus and cron paths that invoke weather directly).

## [0.0.27] - 2026-05-19

### Fixed
- **0°F weather data**: Ruby falsy `0` no longer drops valid zero-degree readings; providers use `WeatherNumeric.valid_weather_data?`.
- **saytime `-c`**: Custom config path from `-c` / `--config` is honored when loading `saytime.ini`.
- **ARGV leak**: Standalone `weather.rb` no longer reads `ARGV[1]` when invoked in-process from `saytime.rb`.
- **Stale timezone**: Location timezone file is ignored when weather is disabled; legacy `/tmp/timezone` is cleared on `--no-weather`.
- **NWS forecast units**: Forecast temperatures in °C are converted to °F when the station reports `temperatureUnit: C`.
- **Open-Meteo `is_day`**: String values `"0"` / `"1"` from the API are handled correctly (night codes no longer treated as day).
- **Unknown conditions**: `WeatherConditions.from_text` returns `nil` instead of defaulting to Clear for unrecognized phrases.
- **Temperature file writes**: Out-of-range values are rejected with a verbose warning instead of writing bad data.
- **Concurrent `/tmp` races**: Per-run scratch files (`temperature.{pid-ts}`, etc.) via `RunContext`; cleaned up on exit.
- **dry-run exit code**: Respects `@critical_error` (non-zero when playback would fail).
- **Geocoding**: Comma-containing location strings pass format validation (coordinate literals).

### Changed
- **GPS + `-l`**: Verbose warning when both GPS mode and an explicit location are set.
- **Night conditions**: Centralized `apply_time_aware_night`; Met.no `_night` symbol suffixes; provider normalization polish.
- **GPS weather**: `location_source = gps` in config enables GPS without requiring `-l` on the CLI.

### Added
- **Modules**: `RunContext`, `WeatherNumeric`.
- **Tests**: `weather_numeric_test.rb`, `saytime_config_test.rb`; extended Open-Meteo and timezone coverage.

## [0.0.26] - 2026-06-05

### Fixed
- **NWS night conditions**: `Mostly Clear` from NWS was mapped to **Mostly Sunny** in `WeatherConditions.from_text`. Nighttime US/GPS lookups now report **Partly Cloudy** (or other non-sunny labels) after dark.
- **NWS night icons**: When the observation icon path includes `/night/` or forecast `isDaytime` is false, **Sunny** / **Mostly Sunny** are downgraded for announcement.

### Added
- **Tests**: `nws_condition_test.rb` and `from_text` cases for Mostly Clear and `adjust_for_night`.

## [0.0.25] - 2026-06-04

### Fixed
- **GPS weather**: `saytime.rb --gps` and in-process weather no longer crash with `undefined method 'empty?' for nil` when no `-l` location is passed.

### Added
- **Tests**: `weather_gps_run_test.rb` covers GPS mode with a nil location.

## [0.0.24] - 2026-06-03

### Fixed
- **saytime sound resolution**: `sound_path` documents `prefer_digits` (meridian uses digits-first; hours/hundred stay en-first).

### Added
- **Tests**: `saytime_regression_audit.rb` runs in CI; meridian paths must use `digits/` when present.

## [0.0.23] - 2026-06-02

### Fixed
- **12-hour a-m/p-m sounds**: Prefer stock Asterisk `digits/a-m.ulaw` and `digits/p-m.ulaw` over package copies in `en/`. Since 0.0.17, `en/p-m.ulaw` from the package could play instead of the correct stock file (reported as “p-m sounds like am”).
- **Debian install**: No longer install package `a-m`/`p-m` into `en/`; postinst removes mistaken `en/` copies when `digits/` stock files exist.

### Added
- **Tests**: Meridian path resolution, greeting/meridian alignment for all hours, and 7:15 PM announcement order.

## [0.0.22] - 2026-06-02

### Fixed
- **12-hour time announcement**: Restored `minute < 10` guard so "oh" is used only for minutes 1–9 (e.g. 2:06 → "two oh six"). Minutes 10–59 no longer get an erroneous "oh" (e.g. 2:10 → "two ten", not "two oh ten").

### Added
- **Tests**: `saytime_time_test.rb` covers 12-hour sound path selection for on-the-hour, oh-minutes, and ten-minute cases.

## [0.0.21] - 2026-05-31

### Fixed
- **4-digit international postcodes**: `-d au` (or `default_country = au` in `weather.ini`) now geocodes 4-digit codes such as `2000` as Australia (Sydney CBD) instead of an ambiguous international lookup.

## [0.0.20] - 2026-05-30

### Fixed
- **Open-Meteo night conditions**: `is_day: 0` was treated as day because of `|| 1` (Ruby falsy zero). Evening codes 1–2 no longer report "Sunny" / "Mostly Sunny" after 20:00 local time.

### Added
- **Verbose observation time**: `-v` logs provider local observation time, timezone, and coordinates.

## [0.0.19] - 2026-05-30

### Added
- **Verbose geocoding**: `-v` logs when `-d` overrides `default_country` in `weather.ini` and shows resolved country, coordinates, and place name for postal lookups.

### Changed
- **README**: Document that `-d` / `--default-country` overrides `weather.ini` without editing the config (e.g. `-d fr -l 75001` for Paris when config says `us`).

## [0.0.18] - 2026-05-30

### Fixed
- **show_* extras on postal/GPS lookups**: `show_wind`, `show_humidity`, `show_precipitation`, and `show_pressure` now appear in weather text output when enabled (provider data was fetched but `@weather_data` was not assigned before formatting).

## [0.0.17] - 2026-05-19

### Added
- **GPS location**: `location_source = gps` in `weather.ini` or `--gps` on `saytime.rb` / `weather.rb` reads coordinates from **gpsd** (with gpspipe fallback and cached last fix).
- **Coordinate literals**: `-l 48.8566,2.3522` passes lat/lon directly without geocoding.
- **`gps_fallback_location`**: optional postal/airport fallback when GPS has no fix.
- Debian package **Recommends: gpsd**.

### Changed
- **Default config**: `weather_provider_random = YES`; `weather_provider` omitted by default (Open-Meteo tried last during rotation).

## [0.0.16] - 2026-05-19

### Fixed
- **saytime timezone**: Location timezone file from weather now takes priority over `ENV['TZ']`; time lookup uses `date` in the target zone (Ruby `Time.now` does not honor runtime `TZ` changes on typical Linux installs).

## [0.0.15] - 2026-05-19

### Added
- **Geocode cache**: Nominatim results cached on disk (default 30 days) to avoid repeat lookups.
- **Timezone cache**: Open-Meteo timezone lookups cached (default 7 days).
- **Airport map cache**: Parsed IATA/ICAO maps persisted between runs.
- **Sound index**: One-time glob per sound directory for faster existence checks.
- **HTTP keep-alive**: Reuses connections per host; 404 responses are not retried.
- **Configurable tuning** in `weather.ini`: `http_probe_timeout`, `geocode_cache_max_age_seconds`, `timezone_cache_max_age_seconds`, `weather_provider_random_max_attempts`, `saytime_play_delay`.

### Changed
- **Random provider mode**: Shorter probe timeout for alternates; max attempts limit (default 3).
- **Airport weather**: Single Open-Meteo call for timezone and supplemental extras when enabled.
- **saytime**: Local time via Ruby `ENV['TZ']` instead of a `date` subprocess.
- **Playback**: Configurable post-play delay; sound concatenation uses `IO.copy_stream`.

## [0.0.14] - 2026-05-19

### Fixed
- **Non-US locations**: `weather_provider = nws` no longer blocks postal-code weather; Open-Meteo is used instead with proper fallback.
- **Random providers**: Location timezone for saytime is always written via Open-Meteo when metno, wttr, or 7timer wins (fixes wrong local time announcements).
- Clearer failure messages listing all providers attempted.

## [0.0.13] - 2026-05-19

### Added
- **`weather_provider_random`**: optional `YES` in `weather.ini` rotates postal-code weather across providers other than `weather_provider`, with fallback on failure (spreads API load).

## [0.0.12] - 2026-05-19

### Fixed
- **saytime.rb**: Resolve `hours.ulaw`, `hundred.ulaw`, and `a-m`/`p-m` from `en/` or `digits/` (fixes missing-file warnings on stock Asterisk sound layouts).

## [0.0.11] - 2026-05-19

### Added
- **`SaytimeWeather.run_weather`**: in-process weather API (used by `saytime.rb` by default).
- **`lib/saytime_weather/weather_script.rb`**: `WeatherScript` class (shared by CLI and library).
- **`lib/saytime_weather/weather_conditions.rb`**: shared condition normalization.
- **Airport timezone**: IATA/ICAO lookups write timezone via Our Airports coordinates + Open-Meteo.
- **Airport supplemental data**: `show_*` options merge Open-Meteo fields when METAR is used.
- **Unit tests** (`test/all.rb`) and `make test-unit` in CI.
- **saytime.rb**: `-c/--config`, `--weather-subprocess`; forwards `-v`, config, and `weather.ini` settings to weather.

### Fixed
- METAR **Light Rain** parsing (`-RA` no longer classified as generic Rain).
- US auto-NWS only when `weather_provider` is unset/default `openmeteo` (explicit `metno`/`wttr`/`7timer` respected).
- **silent=2** skips building time sound files.
- HTTP warnings always logged to stderr; 7Timer API uses HTTPS.
- NWS observation loop capped at 5 stations.

### Changed
- `weather.rb` is a thin wrapper; weather modules load via `weather_entry.rb` without saytime stack.
- `Makefile` syntax-checks metno, wttr, 7timer, and new library files.

## [0.0.9] - 2026-04-06

### Added
- **`lib/saytime_weather/ini.rb`**: shared `SaytimeWeather::Ini.parse_file` for INI parsing (used by weather and saytime config paths).
- **`lib/saytime_weather/constants.rb`**: `HTTP_BUFFER_SIZE`, saytime default flags, and `SAYTIME_PLAY_DELAY`.
- **Weather modules** (`weather_*`): config, geocoding, airports/METAR, Open-Meteo, NWS, units, helpers, sound assembly; `weather.rb` is a thin entry script that includes them.
- **Saytime modules** (`saytime_*`): CLI, config, logging, time formatting, weather subprocess bridge, playback/concat; `saytime.rb` is a thin entry script that includes them.

### Changed
- **`Paths.weather_script_path`**: resolves `weather.rb` via `SaytimeWeather.root` (consistent with packaged layout).
- **`WeatherHelpers#parse_ini_file`** now delegates to `Ini.parse_file`.

## [0.0.10] - 2026-05-01

### Added
- Weather: new no-key providers: MET Norway (`metno`), wttr.in (`wttr`), 7Timer! (`7timer`).

## [0.0.8] - 2026-04-05

### Added
- **`lib/saytime_weather/`**: shared `VERSION`, `Paths` (env-tunable dirs), `Endpoints` (API base URLs), `Network` (timeouts, retries, airports CSV settings), `HttpClient` (retries, errors).
- **`data/special_locations.json`**: named polar/remote locations for coordinate lookup.
- Optional **`weather.ini`** keys: `http_timeout_short`, `http_timeout_long`, `nominatim_delay`, `http_get_retries`, `http_get_retry_sleep`, `airports_cache_max_age_seconds`, `airports_data_url`.
- Environment variables: `SAYTIME_TMP`, `WEATHER_CONFIG`, `SAYTIME_SOUND_ROOT`, `ASTERISK_BIN`.

### Changed
- Debian package ships `lib/` and `data/` under `/usr/share/saytime-weather-rb/`; scripts load library from there when installed to `/usr/sbin/`.

## [0.0.7] - 2026-02-20

### Added
- **weather.rb**: `require 'fileutils'` so `create_default_config` works correctly.
- **saytime.rb**: `--log=FILE` appends run and message log with UTC timestamps (started, finished, info/warn/error).

### Changed
- **weather.rb**: `http_get` retries up to 3 times with 1 second delay between attempts.
- **saytime.rb**: Weather and Asterisk failure messages use exit code `-1` when `$?.exitstatus` is nil.

### Notes
- No support for deprecated `/var/lib/asterisk/sounds` (ASL3). Sound paths remain `/usr/share/asterisk/sounds` and `/tmp/`.
- Audio is ulaw-only; gsm is not supported.

## [0.0.6] - 2026-02-16

- saytime.rb: 12-hour clock uses "oh" for leading minute (e.g. 2:06 → "two oh six") via `letters/o.ulaw` when present.
- saytime.rb: Fix help text indentation for `-m/--method`.
- README: Document 12-hour "oh" behavior.

## [0.0.5] - 2026-01-25

- weather.rb: Fix NoMethodError when using airport codes with additional weather data options.

## [0.0.4] - 2026-01-25

- weather.rb: IATA airport code support, additional weather options (precipitation, wind, pressure, humidity), unit conversions.

## [0.0.3] - 2026-01-19

- saytime.rb: Fix custom sound directory validation, improve playback method and timezone sanitization.
- weather.rb: Safe hash access, buffered condition file reading, write_timezone_file helper.

## [0.0.2] - 2026-01-04

- weather.rb: Multi-word condition handling fixed.
- TZ environment variable support for timezone override.

## [0.0.1] - 2025-12-30

- Initial Debian package release; Ruby implementation with no external gem dependencies.

[0.0.29]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.28...v0.0.29
[0.0.28]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.27...v0.0.28
[0.0.27]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.26...v0.0.27
[0.0.26]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.25...v0.0.26
[0.0.25]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.24...v0.0.25
[0.0.24]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.23...v0.0.24
[0.0.23]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.22...v0.0.23
[0.0.22]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.21...v0.0.22
[0.0.21]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.20...v0.0.21
[0.0.20]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.19...v0.0.20
[0.0.14]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.13...v0.0.14
[0.0.13]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.12...v0.0.13
[0.0.12]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.11...v0.0.12
[0.0.11]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.10...v0.0.11
[0.0.9]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.8...v0.0.9
[0.0.10]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.9...v0.0.10
[0.0.8]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.7...v0.0.8
[0.0.7]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.6...v0.0.7
[0.0.6]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.5...v0.0.6
[0.0.5]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.4...v0.0.5
[0.0.4]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.3...v0.0.4
[0.0.3]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.2...v0.0.3
[0.0.2]: https://github.com/hardenedpenguin/saytime_weather_rb/compare/v0.0.1...v0.0.2
[0.0.1]: https://github.com/hardenedpenguin/saytime_weather_rb/releases/tag/v0.0.1
