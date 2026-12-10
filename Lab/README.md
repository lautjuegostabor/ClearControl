# Grimoire Lab 0.1.0

Independent application and widget extension (com.clearcontrol.lab and com.clearcontrol.lab.controls). No ClearSign dependencies, no App Group, no changes to Grimoire's application or control identifiers. Install with a compatible normal signing method that supports a separate WidgetKit extension; an unsigned IPA is a build artifact, not an installable signed product.

## Experiment
1. Open Lab and run the integral reader diagnostic. Optionally grant Bluetooth permission explicitly.
2. Add the four Lab controls (Estático, Configurable, Conectividad, Sistema); add Sin caché only if the build reports the modifier is available. Make them wide enough to read the time and count.
3. Record the counters. Close Control Center, change original Apple settings, reopen without pressing Lab controls. Repeat with the app suspended. Avoid explicitly refreshing the report during the passive observation.
4. Add the large Informe Lab Home Screen widget, use its refresh button once after the experiment, and tap each row to import that lane's report into the separate app. Share the combined report. The custom URL only transports local diagnostic data at the user's request, not control state or synchronization. It does not execute actions. If importing is unavailable with the signing method, the widget still shows the recorded counts and last timestamps.
5. Compare the actual setting against raw reader values in both processes. A successful scalar read is only a candidate and not proof of correct semantic behavior. No arbitrary entitlement grants, system impersonation, private XPC session takeover, or state writes.

## Boundaries
- The exact 24B156 firmware exports the private WidgetKit modifier; the build tests whether the installed SDK can typecheck it. If unavailable, the comparison control is omitted and the app reports that limitation. No guessed Swift opaque-return ABI.
- No third-party profile enumeration. NEVPNManager checks only configurations authorized for this app.
- MobileWiFi permission checked, not invoked without a verified authorized path; CoreTelephony C call presence checked, not invoked without verified signature; SpringBoard rotation marked blocked rather than guessed.
- CoreBluetooth is adapter power, not necessarily temporary disconnect. CTCellularData is app restriction, not global data switch. Capture may indicate mirroring. All raw values retain source, duration, process and timestamp.
- Timeouts prevent UI waits and prevent reissuing an outstanding private reader. Experimental private APIs can still fail or terminate the extension; unknowns never become OFF.
- App Intent presses log only the diagnostic action. The report widget refreshes explicitly after the experiment. No notifications or Shortcut transport.
