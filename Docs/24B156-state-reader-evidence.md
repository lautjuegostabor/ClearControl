# State-reader audit — exact build 24B156

Scope: iPhone19,7, ordinary signed app and WidgetKit extension, no jailbreak, no privileged entitlements, no external automation for reading. This is an evidence ledger, not a release approval. No production sources changed.

## Evidence
- Firmware run 48658117570, job 149551367100: 23 instruction traces, 25 completed string-xref queries. A successful xref query can return zero results; no verified publisher is implied.
- Full symbolic follow-up run 48661336956 was in progress when this ledger was written.
- Compared Lab/Shared/LabReaders.m on research/grimoire-lab and Shared/GlobalState.swift on development/grimoire-0.6.6-native-cache. App success is not proof of extension success.

## Findings that change the decision
| Control | Evidence and decision |
| --- | --- |
| Wi-Fi | WFClient powered at 0x2bb9e8340 loads one byte from its own object and immediately returns; _updatePowerState writes that field. Reject treating a newly constructed client's default zero as authoritative. Need producer initialization and failure semantics, including Control Center temporary disconnect vs radio off. |
| Cellular | CTCellularDataPlanGetIsEnabled at 0x19df43c3c initializes an output byte to 1, calls a helper and returns the byte without checking a separate result in this wrapper. Do not promote to verified on/off; a failed lower-level read may be indistinguishable from enabled. __CTServerConnectionGetCellularDataSettings at 0x19df4880c uses four incoming registers and rejects null first input; exact prototype, return/error behavior and authorized connection remain unresolved. Existing Lab getDataSettingsSync: remains a candidate only. |
| AirDrop | privateAirDrop.killswitch xref resolves to privacyImprovements getter, not receive mode; reject it. SharingUI singleton discovery candidate not yet established. Need actual receiving-mode reader and three-mode semantics. |
| Hotspot | tetherStateChanged xref reaches SpringBoard startup, not proof of current state. CTTetheringStatus asserted alone is insufficient without semantics, including enabled with no connected clients. |
| VPN | networkextension.statuschanged has consumers in DNS proxy, DNS settings, content filter and VPN connection. Not a VPN-specific boolean. Reject generic tunnel counts and status event as global state; own NEVPNManager scope not user-selected VPN. |
| Flashlight | AVFlashlight flashlightLevel at 0x1ad396adc returns a float from its object's backing storage; no demonstrated direct global query. Public AVFoundation reader was discarded on device. Do not promote private getter until its update source and authorized access are established. |
| Rotation lock | SBOrientationLockManager isUserLocked at 0x224891284 checks its own stored pointer-sized field for nonzero. Local instance is not demonstrated equivalent to SpringBoard's manager. Scene orientation lock request is not the user's global setting. |
| Night Shift | CBBlueLightClient getBlueLightStatus: at 0x22a7d9f70 returns false on missing output/response and copies exactly 40 bytes on success (32 + 8). Existing Lab accepts 32 or 40-byte declared layout; for this exact build 32 is not a credible ABI match. First two byte semantics still require corroboration; scheduled enable and active state are distinct. |
| Reduce white point | AXSettings.reduceWhitePointEnabled candidate; do not infer access or failure semantics from its BOOL signature. |
| Dark mode | App/extension effective traits may differ from global setting. darkmode.changed xref returned no references for the sampled addresses. No evidence that this notification carries global state. |
| No Disturb | dndstatemonitor xref reaches SBDoNotDisturbStateMonitor init, not a publisher. DNDStateService must use app's own identity, and generic Focus cannot be equated with Do Not Disturb. |
| Airplane | RadiosPreferences local read existing; device/app evidence separate from extension and temporary radio semantics. |
| Bluetooth | CoreBluetooth authorized adapter state is useful; distinguish physical adapter from CC temporary disconnect. |
| Low power | ProcessInfo.isLowPowerModeEnabled public API; preserve known behavior. |
| Charger | UIDevice batteryState reports charging/full; compare against existing device validation and charge limit cases. |
| Silent | Existing calibrated ringerstate reader; do not confuse RingerSwitchState metric xref with state publisher. |

## Release gate
For unresolved rows: identify exact setting semantics, authorized read interface and failure contract or document a concrete restriction; preserve unknown as unknown. Validate any reader in both host and extension before promotion. Do not change app signing, production features or generate a new IPA on the basis of this ledger. No claim of exhaustive coverage or runtime validation.
