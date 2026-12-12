# HomeWidgets — staged source import

Source: Clearwidget b707f173b3712c555eb197941951ef438eb9933a (0.5.43 build 49). Host baseline: ClearControl c754dd312934b17cb54869d0dc6f2a9d911e5dab (0.6.13 build 41).

This is a staged, non-buildable integration module. Existing Grimoire targets are unchanged. The widget sources, appearance bridge, host panels, resource generation scripts and relevant regression tests are preserved. The second signing engine, standalone app entry point and recovery tooling are intentionally not imported.

Before enabling the module: namespace widget appearance preference; adapt AppIntents and their execution targets; connect the widget page and permissions; embed the dedicated WidgetKit extension; adapt signing to the exact three-bundle inventory and all-profile readback; preserve build-49 private artwork and font manifest; validate the SDK and resource packaging; add the VPN/renewal control with confirmed outcomes. Source import alone does not imply runtime equivalence.
