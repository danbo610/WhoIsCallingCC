# WhoIsCalling CC

Control Center module for **WhoozItPro / WhoIsCalling** (Daikin-style `CCUIButtonModuleViewController`, runtime CCUI symbols).

## Behaviour

| Action | Effect |
|--------|--------|
| **Tap** | Toggle `WhoIsCallingEnabled` in `com.iarrays.whoiscalling` (same as Settings → WhoozItPro → **Enabled**). Posts `com.iarrays.WhoIsCallingSettingsChangedNotification`. |
| **Long-press** | Cancel CC module expand; open Settings → **WhoozItPro** via `SBUserAgent openURL:allowUnlock:animated:` (`prefs:root=WhoozItPro`). |
| **Highlight** | Module **selected** when enabled is ON (light plate + blue glyph). |

## Build (RootHide)

```bash
export THEOS=~/theos-roothide

cd /Users/danbo/Data/jailbreak/tweak/WhoIsCallingCC
make package THEOS_PACKAGE_SCHEME=roothide FINALPACKAGE=1
```

## Install

```bash
scp packages/*.deb iphone:/tmp/
ssh iphone 'dpkg -i /tmp/com.danbo.whoiscallingcc_*.deb; killall -9 SpringBoard'
```

Then: **Settings → Control Center → Customize** → add **WhoozItPro**.

## Depends

- `com.opa334.ccsupport`
- `ellekit` (or mobilesubstrate)
- WhoIsCalling / WhoozItPro already installed (prefs domain `com.iarrays.whoiscalling`)
