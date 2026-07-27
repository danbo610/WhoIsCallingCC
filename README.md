# WhoIsCalling CC

Control Center module for **WhoozItPro / WhoIsCalling** (Daikin-style `CCUIButtonModuleViewController`, runtime CCUI symbols).

## Behaviour

| Action | Effect |
|--------|--------|
| **Tap** | Toggle `WhoIsCallingEnabled` in `com.iarrays.whoiscalling` (same as Settings → WhoozItPro → **Enabled**). Posts `com.iarrays.WhoIsCallingSettingsChangedNotification`. |
| **Long-press** | Cancel CC module expand; open Settings → **WhoozItPro → Search Cache** via `SBUserAgent openURL:allowUnlock:animated:` (`prefs:root=WhoozItPro&path=Search%20Cache`). |
| **Highlight** | Module **selected** when enabled is ON (light plate + blue glyph). |

## Search Cache deep link

`path=` resolves specifiers by `-[PSSpecifier identifier]`, which is
`id ?: label ?: key`. Stock WhoozItPro labels both the Search Cache group
header and the link cell below it `Search Cache`, so the lookup matched the
header — which has no detail controller, so nothing was pushed.

`layout/DEBIAN/postinst` gives that header an `id` of its own, freeing the name
for the link cell. It is idempotent, verifies the layout before touching
anything, and never fails the install. Because it edits WhoozItPro's own plist,
**a WhoozItPro update reverts it** — reinstall this package to re-apply.

## Icons

`Icon*.png` / `IconWhite*.png` / `IconOn*.png` are generated, not hand-drawn:

```bash
python3 tools/make_icons.py     # rewrites Resources/Icon*.png (needs Pillow)
```

`SettingsIcon*.png` is the source artwork the glyph is modelled on — do not
regenerate it.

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
