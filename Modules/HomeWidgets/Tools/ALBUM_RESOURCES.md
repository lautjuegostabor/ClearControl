# Album resource integrity

Reference: the delivered, corrected ClearWidget v0.5.32 IPA, SHA-256
ad9dde1f5e561faa5ed129ad8e4530776f3486b7e2df10d269a6f786e17646cf.

The GitHub artifacts for 0.5.32 and 0.5.33 do not provide a reliable resource source:
the 0.5.32 delivered IPA was patched separately; 0.5.33 omitted all 23 Album files.
The recovered 0.5.35 IPA retains the existing executable and all other package entries.

This branch contains only hashes and validation/restore logic, not the original font
or third-party images. To package on a runner, provide the verified reference IPA
privately (CW_ALBUM_REFERENCE_IPA in the build environment) or stage the original
files in the extension before the final package checks. The script refuses missing,
modified or duplicate resources. The final IPA is independently checked again.

Do not disable the checks to make CI green. Do not substitute fonts or images.
Use this branch as the base for future changes.
