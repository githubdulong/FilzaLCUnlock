# FilzaLCUnlock

[简体中文](README.md) · English

Removes the "Not Activated" 5-second countdown nag when running Filza (FilzaJailed27 / Filza 5.0.1) inside LiveContainer, and makes the settings page report **FULL ACTIVATED**.

## Features

- Swallows the nag alert created by `-[TGPreferences commitCheckpoint]`
- Forces `Activated = YES` in `-[TGPreferencesTableViewController updateLicense]` / `viewWillAppear:`
- Maps localization keys `settings.trial` / `settings.not_activated` to `settings.full_activated`
- Writes the current device-derived check codes into Filza's three whitelist tables, avoiding the `Found cracker` exception in `viewDidAppear:`
- Writes a diagnostic log to the app's `tmp/filza_lc_unlock.log` (with `probe` timings)

## Compatibility

- Filza 5.0.1 / FilzaJailed27 3.9.1 (arm64)
- Injected as a dylib by LiveContainer (drop into LiveContainer's Tweaks folder)

> The whitelist patch depends on offsets in the Filza main binary (`0xcc11c`, ...) and the first table value `7039`. It validates before writing and skips instead of crashing on mismatch; in that case the settings page still shows activated, but some pages may still throw `Found cracker`. After a Filza update, offsets need re-verification.

## Build

```bash
./build.sh
```

Requires macOS with the iPhoneOS SDK from Xcode.

## How it works

The license check is an obfuscated C call chain (`_HKJ8782637655111` / `_LMJ8236722556444` / `_TUZ8266256544416` → `_ZTL7624417887` → `__uxvkppt_`) that reads serial data from `NSUserDefaults` and compares against three 13×4 whitelist tables.

This dylib only uses ObjC runtime hooks (no writing to `__TEXT`, which is not writable in this environment and whose inlined patch triggers Filza's own anti-crack check), plus one write into `__DATA` whitelist tables.

## Disclaimer

For study and compatibility research on your own device only. Make sure you hold a valid Filza license.
