# Widget recovery — scope and limits

Reference: the user-approved standalone ClearWidget 0.5.43 and the delivered unified Grimoire 1.0.0. Both supplied IPAs are unsigned. The widget executables link the same iOS 27.2 SDK and system frameworks. This does not establish behavior after signing/installing.

Confirmed differences: the unified host registers seven extra widget intents/configurations due to its previews; two extensions now use the same widget extension point; app and extension identifiers changed; development language changed from es to en. Apple documents multiple widget extensions and app/extension shared intents as supported patterns. Neither alone proves the reported failure.

Recovery scope:
- isolate preview metadata, keeping extension tap implementation unchanged;
- on the recognized widgetDescriptors collection only, retain an unmodifiable original descriptor rather than dropping all successful independent copies; preserve existing style mapping, order, unrelated descriptors and controls;
- retain full-result fallback for unrecognized schema or decoding failure;
- regression tests cover mixed failed and successful descriptors, original immutability, native Glass siblings, and preservation of unknown fields.

No visual assets, opacities, geometry, catalog membership, control motor, signing, bundle identifiers, or language changed. No new IPA generated or device verification performed. Confirm the existing macOS tests and metadata audit before any release; a signed iPhone test is still required. This change addresses a confirmed all-or-nothing failure mode, not a proven diagnosis of the user's installed device.

The catalog ordering experiment was withdrawn: no evidence establishes that ordering changes the material. Preserve the user's size grouping. A defect in runtime descriptor delivery cannot be proven from the unsigned archive. The global appearance receipt only reports the aggregate result and masks independent fixed-material outcomes when the global selection is System; investigate per-kind actual values and delivery before changing visual policy.

## Fixed material observation

Added a read-only per-kind probe of original and outgoing result for the four native Glass variants. It uses the existing effective-host Darwin Notify namespace (optional, cosmetic only), with separate timestamped receipt per kind. It never reorders the catalog, refreshes descriptors, changes materials, or claims SpringBoard acceptance. Existing global selection is not needed. Receipts may be absent if no fetch or cross-process transport is available. Tests exercise original and decoded style readback. Device behavior remains unverified.

## Restore descriptor refresh on installation/update

Standalone ClearWidget invoked its own descriptor reload from the appearance panel. The Objective-C bridge is still present in Grimoire but the removed panel left it unused. Restore a bounded one-time request on the first foreground launch per version/build, independent of the global selector. Use the existing checked ABI and effective container identifier, then request timelines for only the three reported affected variants. Preserve the catalog, configurations, visuals and control/signing paths. Callback/timeout is not proof of acceptance. This is a concrete recovery path for stale descriptors, not evidence that staleness is the actual cause.
