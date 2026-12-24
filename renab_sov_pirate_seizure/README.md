# Renab's Sector Sovereignty - Pirate Seizure Compatibility

Version **0.10** (content version 010) | X4 8.00 / Sector Sovereignty 1.11 / SW Interworlds 0.91 HF

## Purpose

The player can manually seize PIR-owned factories in its sovereign sectors for eligible allies with the original Sector Sovereignty operation. This is not a new seizure order or economic system.

## Installation

1. Exit X4. Back up your current campaign save.
2. Extract the ZIP into the X4 installation's `extensions` directory. The result must be:
   `D:\SteamLibrary\steamapps\common\X4 Foundations\extensions\renab_sov_pirate_seizure\content.xml`.
3. Leave the nested `extensions/sector_sovereignty/` folder inside the compatibility extension intact. X4 uses that path to patch the upstream extension, not the base game.
4. Ensure Sector Sovereignty (ws_3693730355), SW Interworlds (SW Interworlds), and Sector Sovereignty's UI requirements are enabled. Enable this extension in the Extensions menu if it is not already enabled. Restart X4 if prompted.
5. Load the existing save, select a player capital ship or fleet, right-click a known PIR factory in a player-owned sector and inspect Sector Sovereignty's custom orders. The normal assessment and confirmation remain mandatory.

The manifest requires both upstream extensions so the XML diffs load after them. No upstream file is replaced. This package is loose XML only; no CAT/DAT extraction or editing is necessary for installation.

## Configuration (optional)

Defaults: PIR (`faction.valarian`) enabled; Black Sun (`faction.blacksun`) disabled. There is no new in-game settings menu.

With X4 closed, edit `extensions/sector_sovereignty/md/seize_station.xml` **inside this extension**. Change the single `$renabPirateTargets` list from `[faction.valarian]` to `[faction.valarian, faction.blacksun]` to opt into Black Sun. Other explicitly chosen faction constants may be added after checking the specific faction's diplomacy; never add `faction.player` or indiscriminately include all pirate-tagged factions. Only PIR's locked owner penalty is protected by this version. Black Sun's relationships are unlocked in SWI 0.91 and its normal owner penalty remains.

For diagnostic logging, the two added `debug_text` actions in the MD and AI diffs default to `chance="100"`. Set either/both to `chance="0"` to disable those messages. No original logging settings change. To see diagnostics use X4's usual debug logging (e.g. launch options `-debug all -logfile debuglog.txt`; file location depends on game profile). The context-menu message reports a hostility exception, not final eligibility. Completion message reports the skipped PIR penalty. The after-action report always accurately says PIR reputation was unchanged.

Restart X4 after editing. Re-run offline validation using the default package before changing settings; the default regression tests intentionally require the shipped allowlist.

## Scope and existing saves

- One target-owner predicate is changed: reject at the original threshold only when the owner is not in the explicit allowlist. Headquarters, shipyards, wharfs, sector ownership, capital ship selection, marine requirements and recipient filter are unchanged. The existing seizure-enabled setting is unchanged.
- The allowlist is assigned in the existing instantiated context-menu cue, immediately after station-owner reputation is read. It needs no initialization on a new campaign, saved global, new persistent cue, or migration of initialized MD settings. The original settings library already runs on game load.
- The original AI order's owner-penalty block is skipped for PIR, and its report reflects this. The original recipient reward is unchanged. Station-level temporary relation boost is left intact. No faction relationship lock, global threshold, recipient blacklist or tax configuration is modified.
- The existing order calls native `set_owner` on the original station, rather than creating a replacement. This patch adds no destruction, spawning, equipment, inventory or module edits. Actual persistence of modules/inventory, staffing, station economy and taxation after transfer depends on X4/SWI and the upstream mod; validate in game.
- This patch preserves upstream behavior, including its marine assessment, resistance and casualty calculations, training, payments, timing, and reports. Inspection of v1.11 found that the AI computes/reports casualties but does not explicitly remove crew in this order; the compatibility patch deliberately does not change that upstream behavior.
- No additional polling, order creation, global state, or save writes. Only manual context-menu and existing completion-path activity.

## Removal

Finish or cancel any active seizure using normal gameplay and close any assessment before uninstalling. Exit X4 and disable/remove only the `renab_sov_pirate_seizure` folder, then restart. Original eligibility returns. Already completed native ownership transfers and rewards are not rolled back. Do not disable this extension mid-seizure if you want the PIR penalty protection to remain active for that operation.

## Compatibility

Verified offline against installed X4 800, Sector Sovereignty 111 and SWI 091 catalogs. Other versions or extensions altering the same target or completion blocks need revalidation. The original mod discovers recipient factions and applies its own relationship threshold; the PIR exception deliberately does not alter recipient eligibility. Confirm Hapes is offered in the current save.

Run the offline tests from the project/package root using PowerShell 7:

```powershell
pwsh -NoProfile -File .\tests\Verify.ps1
# Alternate installation:
pwsh -NoProfile -File .\tests\Verify.ps1 -Game 'D:\SteamLibrary\steamapps\common\X4 Foundations'
```

The validator reads installed catalogs (checks extracted entry hashes), checks upstream manifests and faction locks, applies differential operations with exactly-one XPath matches, validates merged XML against installed schemas, checks regression invariants and models menu eligibility scenarios. It does not execute X4's MD expression engine or launch the game.
