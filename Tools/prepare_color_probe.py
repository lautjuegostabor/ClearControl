"""Expose WidgetKit's existing bitmap modifier in a build-local interface copy."""
import re
import shutil
import subprocess
from pathlib import Path

sdk = subprocess.check_output(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"], text=True).strip()
framework = Path(sdk) / "System/Library/Frameworks/WidgetKit.framework"
staging = Path("build/ColorProbeSDK/WidgetKit.framework")
shutil.copytree(framework, staging, dirs_exist_ok=True, symlinks=False)
symbol = "$s7SwiftUI21ControlWidgetTemplateP0D3KitE23rasterizedImagesAllowedQryF"
assert symbol in (staging / "WidgetKit.tbd").read_text(), "Bitmap modifier absent from this SDK"

modules = staging / "Modules/WidgetKit.swiftmodule"
interfaces = list(modules.glob("*.swiftinterface"))
assert interfaces, "WidgetKit interfaces missing"
for path in interfaces:
    # Keep public and private imports consistent. Start with the matching public API.
    public = path.with_name(path.name.replace(".private.swiftinterface", ".swiftinterface").replace(".package.swiftinterface", ".swiftinterface"))
    source = public.read_text()
    if "func rasterizedImagesAllowed()" not in source:
        match = re.search(r"(?m)^(\s*)([^\n]*?public func )tint\(_ tint:[^\n]*?( -> some [^\n]*ControlWidgetTemplate)[ \t]*$", source)
        assert match, f"Expected control tint declaration in {path}"
        decl = match.group(1) + match.group(2) + "rasterizedImagesAllowed()" + match.group(3)
        source = source[:match.end()] + "\n" + decl + source[match.end():]
    path.write_text(source)
for binary in modules.glob("*.swiftmodule"):
    if binary.is_file():
        binary.unlink()
