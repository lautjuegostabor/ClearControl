# Crystal v3 — resource-only revision of 0.5.35 (41)

Delivered IPA SHA-256: 3a0e06d83b50db5e08b4e6230d023561ac861a42b4f388a177682e482c029ced.

The delivered revision replaces exactly one entry, CrystalMediumSurface.png, in the
restored-Album IPA. Both executables and all 23 original Album assets are unchanged.
The original artwork is the user's IMG_6090.png (decoded RGBA hash pinned in generator).
Stage it at OriginalAssets/IMG_6090.png or provide CW_ORIGINAL_FRAME privately.
Keep the existing Album resource verification; also stage the verified Album reference
as documented in ALBUM_RESOURCES.md.

The rail surround and panel outline come from that original image, mapped to the
1134x530 screenshot geometry. The live keys remain in SwiftUI. The base is darkened
20% before the existing highlight layers, not the content or the native outer rim.
This is calibrated to the user's current Medium geometry, not device-tested universal
layout. A future generalization should render the original details in a separate
aspect-fit SwiftUI layer. No build was triggered for this resource-only revision.
