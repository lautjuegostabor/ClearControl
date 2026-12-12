#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/Modules/HomeWidgets"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
run_test() {
  local name="$1"; shift
  xcrun swiftc -swift-version 5 "$@" -o "$tmp/$name"
  "$tmp/$name"
}
run_test appearance Widget/AppearanceState.swift Tests/AppearanceStateTests.swift
run_test weather Widget/WeatherService.swift Widget/WidgetLocation.swift Widget/AppleWeatherInput.swift Widget/GlassSmallForecast.swift Widget/ActivityData.swift Widget/ShortcutReceipt.swift Tests/WeatherTests.swift
run_test geometry Widget/Medium04Geometry.swift Tests/Medium04GeometryTests.swift
run_test album Widget/AlbumWeatherGlyph.swift Widget/AlbumSchedule.swift Tests/AlbumWeatherTests.swift
run_test interaction Widget/WidgetInteraction.swift Tests/InteractionTests.swift
run_test battery Widget/SmallInfoBatteryPolicy.swift Tests/SmallInfoBatteryTests.swift
run_test events Widget/HelloEventPolicy.swift Tests/HelloEventTests.swift
xcrun --sdk macosx clang -fobjc-arc -fblocks -DGW_GLASS_TESTING=1 -Wall -Wextra -framework Foundation Widget/GlassDescriptorHook.m Tests/GlassDescriptorTests.m -o "$tmp/glass"
"$tmp/glass"
xcrun --sdk macosx clang -fsyntax-only -Wall -Wextra -Werror -I Native/AppearanceNotify/include Tests/AppearanceNotifySDKProbe.c
xcrun swiftc -swift-version 5 -I Native/AppearanceNotify/include Widget/AppearanceState.swift Widget/AppearanceNotify.swift Tests/AppearanceNotifyTests.swift -o "$tmp/notify"
marker="$tmp/ready"
scope="com.grimoire.citest.$(uuidgen)"
"$tmp/notify" producer "$scope" "$marker" &
producer=$!
trap 'kill "$producer" 2>/dev/null || true; rm -rf "$tmp"' EXIT
for i in {1..100}; do
  test ! -f "$marker" || break
  sleep 0.05
done
test -f "$marker"
"$tmp/notify" consumer "$scope" "$marker"
wait "$producer"
trap 'rm -rf "$tmp"' EXIT
python3 Tools/audit_widget_catalog.py
