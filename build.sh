#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Vorssaint

# Builds Sfera, assembles the .app bundle, signs it and (with --install)
# installs it into /Applications.
#
# The bundle is staged in a temporary directory outside ~/Documents: folders synced
# by File Provider gain xattrs (com.apple.provenance etc.) that invalidate codesign.
set -euo pipefail
cd "$(dirname "$0")"

# The icon catalog and the bundle are staged in temp dirs; sweep both however
# the script ends.
ICON_TMP=""
STAGE_TMP=""

cleanup() {
    [[ -n "$ICON_TMP" ]] && rm -rf "$ICON_TMP"
    [[ -n "$STAGE_TMP" ]] && rm -rf "$STAGE_TMP"
    return 0
}
trap cleanup EXIT
# zsh runs the EXIT trap when the script is hung up, but not when it is
# interrupted or terminated; route those through exit so a Ctrl-C partway
# into the build sweeps like any other ending.
trap 'exit 1' INT TERM HUP

# Flags: --dev builds the local-only "Sfera (Developer)" variant (its own
# bundle id, so it coexists with the official app); --install puts it in /Applications.
DEV=0
INSTALL=0
TEST=0
TEST_ARGS=()
for arg in "$@"; do
    case "$arg" in
        --dev)     DEV=1 ;;
        --install) INSTALL=1 ;;
        --test)    TEST=1 ;;
        --test-suite=*) TEST=1; TEST_ARGS+=("--suite=${arg#*=}") ;;
        --list-tests) TEST=1; TEST_ARGS+=(--list) ;;
    esac
done

if (( DEV )); then
    APP_NAME="Sfera Guro (Developer)"
    EXECUTABLE="SferaDeveloper"
    APP_BUNDLE_ID="local.valerii.sfera.dev"
    BUILD_VARIANT_FLAGS=(-D SFERA_DEVELOPMENT)
    APP_OPTIMIZATION_FLAGS=(-Onone)
    BUILD_CONFIGURATION="debug"
else
    APP_NAME="Sfera Guro"
    EXECUTABLE="Sfera"
    APP_BUNDLE_ID="local.valerii.sfera"
    BUILD_VARIANT_FLAGS=()
    APP_OPTIMIZATION_FLAGS=(-O)
    BUILD_CONFIGURATION="release"
fi
# Now Playing is read through /usr/bin/perl loading this library; see
# Sources/NowPlayingAdapter. Staged under Contents/Frameworks, signed on its own.
NOW_PLAYING_ADAPTER_ID="$APP_BUNDLE_ID.now-playing"
NOW_PLAYING_ADAPTER="libSferaNowPlaying.dylib"
# What neural networks start to speak MCP with the app.
MCP_PROGRAM="sfera-mcp"
TARGET="arm64-apple-macosx14.0"
ENTITLEMENTS="Resources/Sfera.entitlements"
LEGACY_IDENTITY="Vorssaint Utils Signing"

developer_id_identity() {
    security find-identity -v -p codesigning 2>/dev/null \
        | grep 'Developer ID Application' \
        | head -1 \
        | sed -E 's/.*"(.*)".*/\1/' || true
}

# A find-identity listing also names certificates codesign then rejects (an
# expired one fails the build with errSecInternalComponent), and -v excludes
# every self-signed one; ask codesign itself with a throwaway copy of /bin/echo.
legacy_identity_installed() {
    local probe signed=1
    # A locked keychain still lists its identities but cannot sign with them,
    # and this one is locked after every reboot; unlock it before asking.
    security unlock-keychain -p vorssaint-signing \
        "$HOME/Library/Keychains/vorssaint-signing.keychain-db" 2>/dev/null || true
    probe="$(mktemp)"
    cp /bin/echo "$probe"
    /usr/bin/codesign --force --strip-disallowed-xattrs --sign "$LEGACY_IDENTITY" "$probe" \
        >/dev/null 2>&1 && signed=0
    rm -f "$probe"
    return $signed
}

# Any build that lands in /Applications needs a stable signature, not just the
# Developer one: macOS ties Accessibility and Screen Recording grants to the
# exact binary hash, so an ad-hoc rebuild orphans them while System Settings
# keeps showing them as granted, and no new prompt ever appears. A plain
# --install strands them under the released bundle id, on the app the user
# actually relies on. When no identity is installed, create the stable local one
# up front instead of falling through to ad-hoc — setup-signing.sh is free,
# offline and idempotent. Gating on the install rather than the variant keeps
# this off CI, where neither ci.yml nor release.yml passes --install.
if (( DEV || INSTALL )) && [[ -z "$(developer_id_identity)" ]] \
    && ! legacy_identity_installed; then
    echo "▸ No signing identity installed; creating the stable local one…"
    if ! ./Tools/setup-signing.sh; then
        echo "  ⚠ Tools/setup-signing.sh failed; signing ad-hoc instead." >&2
        echo "    Accessibility and Screen Recording grants will not survive rebuilds:" >&2
        echo "    System Settings will show them as granted while the app is not trusted." >&2
        echo "    After fixing the identity, clear the stale grant once with:" >&2
        echo "      tccutil reset Accessibility $APP_BUNDLE_ID" >&2
    fi
fi

codesign_with_timestamp_retry() {
    local attempt
    for attempt in 1 2 3; do
        if /usr/bin/codesign "$@"; then
            return 0
        fi
        if (( attempt < 3 )); then
            echo "  Developer ID signing failed; retrying ($((attempt + 1))/3)"
            sleep "$attempt"
        fi
    done
    return 1
}

write_swift_output_file_map() {
    local output_file="$1"
    local object_dir="$2"
    shift 2
    local source artifact

    {
        print -r -- "{"
        print -r -- "  \"\": {"
        print -r -- "    \"swift-dependencies\": \"$object_dir/master.swiftdeps\""
        print -r -- "  }"
        for source in "$@"; do
            artifact="${source//\//__}"
            artifact="${artifact%.swift}"
            print -r -- ","
            print -r -- "  \"$source\": {"
            print -r -- "    \"object\": \"$object_dir/$artifact.o\","
            print -r -- "    \"swift-dependencies\": \"$object_dir/$artifact.swiftdeps\""
            print -r -- "  }"
        done
        print -r -- "}"
    } > "$output_file"
}

finalize_installed_bundle_after_child() {
    local bundle="$1"
    local adapter="$bundle/Contents/Frameworks/$NOW_PLAYING_ADAPTER"
    local devid
    devid="$(developer_id_identity)"

    echo "▸ Finalizing installed signature…"
    sleep 3
    if [[ -n "$devid" ]]; then
        [[ -f "$adapter" ]] && codesign_with_timestamp_retry --force --strip-disallowed-xattrs \
            --options runtime --timestamp --identifier "$NOW_PLAYING_ADAPTER_ID" --sign "$devid" "$adapter"
        codesign_with_timestamp_retry --force --strip-disallowed-xattrs --options runtime --timestamp \
            --entitlements "$ENTITLEMENTS" --sign "$devid" "$bundle"
    elif legacy_identity_installed; then
        [[ -f "$adapter" ]] && /usr/bin/codesign --force --strip-disallowed-xattrs \
            --identifier "$NOW_PLAYING_ADAPTER_ID" --sign "$LEGACY_IDENTITY" "$adapter"
        /usr/bin/codesign --force --strip-disallowed-xattrs --sign "$LEGACY_IDENTITY" "$bundle"
    else
        [[ -f "$adapter" ]] && /usr/bin/codesign --force --strip-disallowed-xattrs \
            --identifier "$NOW_PLAYING_ADAPTER_ID" --sign - "$adapter"
        /usr/bin/codesign --force --strip-disallowed-xattrs --sign - "$bundle"
    fi
    [[ -f "$adapter" ]] && /usr/bin/codesign --verify --strict "$adapter"
    /usr/bin/codesign --verify --deep --strict "$bundle"
    echo "✓ Signature ready: $bundle"
}

if (( INSTALL && ! TEST )) && [[ "${SFERA_INSTALL_CHILD:-0}" != "1" ]]; then
    SFERA_INSTALL_CHILD=1 "$0" "$@"
    child_status=$?
    if (( child_status != 0 )); then
        exit "$child_status"
    fi
    finalize_installed_bundle_after_child "/Applications/$APP_NAME.app"
    exit 0
fi

# Prefer the macOS 26 SDK when present: the 27 SDK turns SwiftUI property wrappers
# into macros (SwiftUIMacros plugin) that the Command Line Tools cannot load yet.
PINNED_SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk"
if [[ -n "${DEVELOPER_DIR:-}" ]]; then
    SDK="$(xcrun --show-sdk-path)"
elif [[ -d "$PINNED_SDK" ]]; then
    SDK="$PINNED_SDK"
else
    SDK="$(xcrun --show-sdk-path)"
fi
SDK_COMPAT_FLAGS=()
VM_STATISTICS_COMPAT_FLAGS=(-I Sources/VMStatisticsCompat)
HID_EVENT_SYSTEM_FLAGS=(-I Sources/HIDEventSystem)
if [[ "$SDK" == "$PINNED_SDK" ]]; then
    # Swift 6.4 can read the SDK 26 interfaces when given their compiler version.
    SDK_COMPAT_FLAGS=(-Xfrontend -interface-compiler-version -Xfrontend 6.3.2)
fi

# The defaults migrations under test need a real UserDefaults suite, and every
# suite leaves an empty plist in ~/Library/Preferences. The tests already clear
# the domains, but cfprefsd writes the emptied file back out around the time the
# process that owned it exits, so only a caller that outlives the run can remove
# them. `PreferenceNamespaceTests` scans every compiled Swift test file against
# these namespaces, which keeps this sweep complete without a second list.
discard_test_preferences() {
    local preferences="${1:-$HOME/Library/Preferences}" name attempt
    local survivors=0 quiet_passes=0
    # cfprefsd can recreate an emptied domain after the first removal. Require
    # two quiet checks, but keep a hard limit so persistent failures still fail CI.
    for attempt in {1..10}; do
        for name in "vorss.tests." "local.valerii.sfera.tests."; do
            rm -f "$preferences"/$name*.plist(N)
        done
        rm -f "$preferences/metrics-tests.plist"
        sleep 0.2
        survivors=$(find "$preferences" -maxdepth 1 \
            \( -name "vorss.tests.*.plist" -o -name "local.valerii.sfera.tests.*.plist" \
               -o -name "metrics-tests.plist" \) 2>/dev/null | wc -l | tr -d ' ')
        if [[ "$survivors" == "0" ]]; then
            quiet_passes=$((quiet_passes + 1))
            if (( quiet_passes == 2 )); then return 0; fi
        else
            quiet_passes=0
        fi
    done
    echo "✗ test preferences did not settle in $preferences ($survivors remaining)" >&2
    return 1
}

# Standalone automated tests: pure contracts plus isolated disk, subprocess,
# keyboard-data and media fixtures. No application windows or device capture.
if (( TEST )); then
    python3 Tests/generate_sources.py
    TEST_OBJECT_DIR="build/objects/tests"
    mkdir -p "$TEST_OBJECT_DIR"
    TEST_SOURCES=(
        Sources/Sfera/Core/Defaults.swift
        Sources/Sfera/Core/NotchStrings.swift
        Sources/Sfera/Core/NotchTourStrings.swift
        Sources/Sfera/Core/NotchEditorStrings.swift
        Sources/Sfera/UI/SoftButtonStyle.swift
        Sources/Sfera/UI/Settings/NotchSettingsTabRow.swift
        Sources/Sfera/Services/IconStudio/FolderArt.swift
        Sources/Sfera/Services/IconStudio/IconStudio.swift
        Sources/Sfera/Core/NotchActivityStrings.swift
        Sources/Sfera/Services/Notch/NotchTimerSupport.swift
        Sources/Sfera/Services/Notch/NotchAppFullscreen.swift
        Sources/Sfera/Services/Notch/NotchTimerAlert.swift
        Sources/Sfera/UI/Notch/NotchIslandAlert.swift
        Sources/Sfera/Services/Notch/NotchAccessorySupport.swift
        Sources/Sfera/Core/NotchMusicExtrasStrings.swift
        Sources/Sfera/Core/NotchClipboardSizeStrings.swift
        Sources/Sfera/Services/Notch/NotchLyricsSupport.swift
        Sources/Sfera/Services/Notch/NotchQueueSupport.swift
        Sources/Sfera/Services/Notch/NotchPreferredPlayer.swift
        Sources/Sfera/Core/NotchFilesStrings.swift
        Sources/Sfera/Services/Notch/NotchDownloadSupport.swift
        Sources/Sfera/Services/Notch/NotchDownloadProgressObserver.swift
        Sources/Sfera/Core/NotchCalendarStrings.swift
        Sources/Sfera/Core/NotchNotificationStrings.swift
        Sources/Sfera/Core/NotchGestureStrings.swift
        Sources/Sfera/Core/NotchLockScreenStrings.swift
        Sources/Sfera/Services/Notch/NotchLockScreenSupport.swift
        Sources/Sfera/Services/Notch/NotchGestureSupport.swift
        Sources/Sfera/Services/Notch/NotchSectionPaging.swift
        Sources/Sfera/Services/Notch/NotchSliderEditing.swift
        Sources/Sfera/Services/Notch/NotchNotificationSupport.swift
        Sources/Sfera/Services/Notch/NotchNotificationReaderCore.swift
        Sources/Sfera/Services/Notch/NotchCalendarSupport.swift
        Sources/Sfera/Services/Notch/NotchKeepAwakeSupport.swift
        Sources/Sfera/Services/Notch/NotchSupport.swift
        Sources/Sfera/Services/Notch/NotchSectionBar.swift
        Sources/Sfera/Services/Notch/NotchAudioLevelSupport.swift
        Sources/Sfera/Services/Notch/NotchVolumeKeyGate.swift
        Sources/Sfera/Services/Notch/NotchMusicSupport.swift
        Sources/Sfera/UI/Notch/NotchDecorativeClock.swift
        Sources/Sfera/Services/Notch/NotchBrowserArtworkSupport.swift
        Sources/Sfera/UI/Notch/NotchEqualizerBars.swift
        Sources/Sfera/UI/Notch/NotchScrollEdgeFade.swift
        Sources/Sfera/UI/WindowVisibilityReader.swift
        Sources/Sfera/Services/Notch/NotchMusicAutomationSupport.swift
        Sources/Sfera/Services/Notch/NotchMusicAutomation.swift
        Sources/Sfera/Services/Notch/NotchPlaybackSource.swift
        Sources/Sfera/Services/Notch/NotchPlaybackCommand.swift
        Sources/Sfera/Services/Notch/NotchMusicCommandWriter.swift
        Sources/Sfera/Core/FeatureCatalog.swift
        Sources/Sfera/Core/FeaturePresets.swift
        Sources/Sfera/Core/FeatureHubStrings.swift
        Sources/Sfera/Core/ShortcutSettingsStrings.swift
        Sources/Sfera/Core/SettingsBackupSupport.swift
        Sources/Sfera/Core/BackupStrings.swift
        Sources/Sfera/Core/ScreenshotStrings.swift
        Sources/Sfera/Core/RecentCaptureStrings.swift
        Sources/Sfera/Core/RecorderStrings.swift
        Sources/Sfera/Core/RecorderShareStrings.swift
        Sources/Sfera/Core/WallpaperStrings.swift
        Sources/Sfera/Services/Wallpaper/WallpaperSupport.swift
        Sources/Sfera/Core/ScratchpadStrings.swift
        Sources/Sfera/Core/FeedbackStrings.swift
        Sources/Sfera/Core/RadialMenuStrings.swift
        Sources/Sfera/Core/MenuBarAppearanceStrings.swift
        Sources/Sfera/Core/AppAppearance.swift
        Sources/Sfera/Core/AppearanceStrings.swift
        Sources/Sfera/Core/GeneralSettingsStrings.swift
        Sources/Sfera/Core/SettingsPageStrings.swift
        Sources/Sfera/Core/BatteryTimeStrings.swift
        Sources/Sfera/Core/CPUCoreStrings.swift
        Sources/Sfera/Core/MonitorLayoutStrings.swift
        Sources/Sfera/Core/KeepAwakeStrings.swift
        Sources/Sfera/Core/PermissionGuideStrings.swift
        Sources/Sfera/Services/RadialMenu/RadialMenuSupport.swift
        Sources/Sfera/Services/RadialMenu/CapsuleMenuLayout.swift
        Sources/Sfera/Services/QuickTools/ScratchpadSupport.swift
        Sources/Sfera/Services/QuickTools/ScratchpadArchive.swift
        Sources/Sfera/Services/QuickTools/ScratchpadStore.swift
        Sources/Sfera/Services/Recorder/RecorderSupport.swift
        Sources/Sfera/Services/Recorder/RecorderSampleTiming.swift
        Sources/Sfera/Services/Recorder/RecorderWriter.swift
        Sources/Sfera/Services/Recorder/RecorderCaptureEngine.swift
        Sources/Sfera/Core/RecorderExportStrings.swift
        Sources/Sfera/Services/Recorder/RecorderComposer.swift
        Sources/Sfera/Services/Recorder/RecorderComposerPlan.swift
        Sources/Sfera/Services/Recorder/RecorderCursorSprite.swift
        Sources/Sfera/Services/Recorder/RecorderTextRenderer.swift
        Sources/Sfera/Services/Recorder/RecorderImageRenderer.swift
        Sources/Sfera/Services/Recorder/RecorderExporter.swift
        Sources/Sfera/Services/Recorder/RecorderGIFClipboard.swift
        Sources/Sfera/Services/Recorder/RecorderGIFWriter.swift
        Sources/Sfera/Services/Recorder/RecorderGIFWorkspace.swift
        Sources/Sfera/Services/Recorder/RecorderComposition.swift
        Sources/Sfera/Services/Recorder/RecordingSharingSupport.swift
        Sources/Sfera/Services/PrivateFileStore.swift
        Sources/Sfera/Services/JarvisBridge/JarvisBridgeSecret.swift
        Sources/Sfera/Services/JarvisBridge/AIAccess.swift
        Sources/SferaMCP/MCPServer.swift
        Sources/SferaMCP/SferaTools.swift
        Sources/Sfera/Services/Recorder/RecorderTakeStore.swift
        Sources/Sfera/Services/Recorder/RecorderPresetImageStore.swift
        Sources/Sfera/Services/Recorder/RecorderMotion.swift
        Sources/Sfera/Services/Recorder/RecorderPointerTrack.swift
        Sources/Sfera/Services/Recorder/RecorderTypingTrack.swift
        Sources/Sfera/Services/Recorder/RecorderTimeline.swift
        Sources/Sfera/Services/Recorder/RecorderTextOverlay.swift
        Sources/Sfera/Services/Recorder/RecorderImageOverlay.swift
        Sources/Sfera/Services/Recorder/RecorderBlurRegion.swift
        Sources/Sfera/Services/Recorder/RecorderEditDocument.swift
        Sources/Sfera/Core/AppInfo.swift
        Sources/Sfera/Core/GlobalShortcut.swift
        Sources/Sfera/Core/SymbolicHotKeys.swift
        Sources/Sfera/Services/SystemShortcutTakeoverSupport.swift
        Sources/Sfera/Core/Localization.swift
        Sources/Sfera/Core/Localizations/Strings+*.swift
        Sources/Sfera/Core/SettingsCommonStrings.swift
        Sources/Sfera/Services/Display/DisplayPower.swift
        Sources/Sfera/Services/ImageFileSupport.swift
        Sources/Sfera/Core/FeatureStrings.swift
        Sources/Sfera/Core/EdgeLightStrings.swift
        Sources/Sfera/Core/WhatsAppDownloadStrings.swift
        Sources/Sfera/Core/WhatsAppOrganizerStrings.swift
        Sources/Sfera/Core/ReleaseNotes.swift
        Sources/Sfera/Core/ReleaseDigest.swift
        Sources/Sfera/Core/ReleaseChangeAliases.swift
        Sources/Sfera/Core/WhatsNewStrings.swift
        Sources/Sfera/Services/GeneralPasteboardAccess.swift
        Sources/Sfera/Services/Clipboard/ClipboardHistoryWrite.swift
        Sources/Sfera/Services/Audio/AirPlayRouteManager.swift
        Sources/Sfera/Services/Audio/MixerRoutingSupport.swift
        Sources/Sfera/UI/MenuPanel/MixerPercentNativeTextField.swift
        Sources/Sfera/UI/MenuPanel/MixerAppDragSource.swift
        Sources/Sfera/Services/Audio/BoostLimiter.swift
        Sources/Sfera/Services/Audio/MixerRender.swift
        Sources/Sfera/Services/Audio/PreciseVolumeRollerSupport.swift
        Sources/Sfera/Services/DockPreview/DockPreviewSupport.swift
        Sources/Sfera/Services/DockPreview/DockAutohideHold.swift
        Sources/Sfera/Services/SpacesOrder/SpacesOrderHold.swift
        Sources/Sfera/Services/Homebrew/HomebrewSupport.swift
        Sources/Sfera/Services/Homebrew/HomebrewEnvironment.swift
        Sources/Sfera/Services/Clipboard/ClipboardHistorySupport.swift
        Sources/Sfera/Core/ColorValue.swift
        Sources/Sfera/Services/Clipboard/ClipboardAutoClearSupport.swift
        Sources/Sfera/Services/AutoQuit/AutoQuitSupport.swift
        Sources/Sfera/Services/Shelf/ShelfSupport.swift
        Sources/Sfera/Services/Shelf/ShelfFilePromiseTransfer.swift
        Sources/Sfera/Core/ShelfPromiseDeliveryStrings.swift
        Sources/Sfera/Services/Update/UpdateInstallerSupport.swift
        Sources/Sfera/Services/Update/UpdateServiceSupport.swift
        Sources/Sfera/Services/InstalledApps.swift
        Sources/Sfera/Services/LaunchAtLoginSupport.swift
        Sources/Sfera/UI/Settings/SettingsSearchSupport.swift
        Sources/Sfera/UI/Settings/SettingsSidebarSupport.swift
        Sources/Sfera/UI/Settings/FeatureVisibilitySupport.swift
        Sources/Sfera/UI/Onboarding/WhatsNewSupport.swift
        Sources/Sfera/UI/Settings/SettingsWindow.swift
        Sources/Sfera/Core/SettingsNavigationStrings.swift
        Sources/Sfera/App/MenuBarSpacingSupport.swift
        Sources/Sfera/App/MenuBarAllowanceSupport.swift
        Sources/Sfera/App/ReopenRequestSupport.swift
        Sources/Sfera/App/StatusItemAnchorSupport.swift
        Sources/Sfera/Services/DockClick/DockClickSupport.swift
        Sources/Sfera/Services/Finder/CutPasteProgressSupport.swift
        Sources/Sfera/Services/MouseExceptions/MouseAppExceptionSupport.swift
        Sources/Sfera/Services/WindowServerSupport.swift
        Sources/Sfera/Services/WindowMaximizerSupport.swift
        Sources/Sfera/Core/ClipboardIgnoredAppsStrings.swift
        Sources/Sfera/Core/ClipboardRetentionStrings.swift
        Sources/Sfera/Core/WindowLayoutIgnoredAppsStrings.swift
        Sources/Sfera/Services/WindowLayout/WindowLayoutIgnoredApps.swift
        Sources/Sfera/Core/WindowPreviewExclusionStrings.swift
        Sources/Sfera/Core/WindowMaximizerExclusionStrings.swift
        Sources/Sfera/Core/SwitcherAppRulesStrings.swift
        Sources/Sfera/Services/QuickTools/QuickToolsSupport.swift
        Sources/Sfera/Services/QuickTools/MicMuteSupport.swift
        Sources/Sfera/Services/QuickTools/ScreenshotCapturePolicy.swift
        Sources/Sfera/Services/QuickTools/ScreenshotSupport.swift
        Sources/Sfera/Services/QuickTools/ScreenshotCanvasSupport.swift
        Sources/Sfera/UI/Settings/ScreenCaptureToolPicker.swift
        Sources/Sfera/UI/Settings/SettingsGlassControls.swift
        Sources/Sfera/UI/Settings/SettingsLayout.swift
        Sources/Sfera/UI/Settings/SettingsFields.swift
        Sources/Sfera/UI/GuroStudioControls.swift
        Sources/Sfera/UI/Settings/MonitorToken.swift
        Sources/Sfera/Services/QuickTools/ScreenshotRenderer.swift
        Sources/Sfera/Services/QuickTools/ScreenshotImageLayerRendering.swift
        Sources/Sfera/Services/QuickTools/RecentCaptureStore.swift
        Sources/Sfera/Services/QuickTools/ScreenshotSharingSupport.swift
        Sources/Sfera/Services/QuickTools/WindowActivationPolicy.swift
        Sources/Sfera/Core/InputSourceSelection.swift
        Sources/Sfera/Services/SessionActivity.swift
        Sources/Sfera/Services/SessionActivitySupport.swift
        Sources/Sfera/Services/EventTimestamp.swift
        Sources/Sfera/Services/ScrollWheelSupport.swift
        Sources/Sfera/Services/HorizontalWheelScrolling.swift
        Sources/Sfera/Services/AssistiveKeyboard.swift
        Sources/Sfera/Services/Switcher/SwitcherModels.swift
        Sources/Sfera/Services/Switcher/WindowServerCaptureQueue.swift
        Sources/Sfera/Services/Switcher/SwitcherSupport.swift
        Sources/Sfera/Services/Switcher/SpaceHopSupport.swift
        Sources/Sfera/Services/Switcher/WindowUseOrder.swift
        Sources/Sfera/Services/Metrics/MetricFormat.swift
        Sources/Sfera/Services/Metrics/VMStatisticsDecoder.swift
        Sources/Sfera/Services/KeepAwakeAutomationSupport.swift
        Sources/Sfera/Services/SudoersSupport.swift
        Sources/Sfera/Services/Metrics/BatteryTimeSupport.swift
        Sources/Sfera/Services/Metrics/BatteryPowerSupport.swift
        Sources/Sfera/Services/BoundedProcessRunner.swift
        Sources/Sfera/Services/DetachedProcess.swift
        Sources/Sfera/Services/ShellSupport.swift
        Sources/Sfera/Services/Metrics/NetworkProcessSupport.swift
        Sources/Sfera/Services/Metrics/NetworkSampler.swift
        Sources/Sfera/Services/Metrics/NetworkAddressService.swift
        Sources/Sfera/Services/Metrics/SpeedTest.swift
        Sources/Sfera/Services/Metrics/PeripheralBatterySampler.swift
        Sources/Sfera/Services/Metrics/PeripheralBatterySupport.swift
        Sources/Sfera/Services/Metrics/DiskSupport.swift
        Sources/Sfera/Services/Metrics/MonitorSamplingPolicy.swift
        Sources/Sfera/Services/Metrics/CPUCoreSampler.swift
        Sources/Sfera/Services/Metrics/MaxCapacityProbe.swift
        Sources/Sfera/Services/Metrics/TemperatureSensorSelector.swift
        Sources/Sfera/Services/Metrics/SustainedAlertGate.swift
        Sources/Sfera/Services/WindowLayout/WindowLayoutSupport.swift
        Sources/Sfera/Services/WindowLayout/WindowGestureSupport.swift
        Sources/Sfera/Core/WindowDirectionalStrings.swift
        Sources/Sfera/Core/PointerDisplayStrings.swift
        Sources/Sfera/Core/GraphScaleStrings.swift
        Sources/Sfera/Core/NotchLowBatteryStrings.swift
        Sources/Sfera/Services/CleaningMode/CleaningUnlockCounter.swift
        Sources/Sfera/Services/CleaningMode/CleaningMouseReleaseGate.swift
        Sources/Sfera/Services/Display/LidDimmingSupport.swift
        Sources/Sfera/Services/Cleaner/CleanerSupport.swift
        Sources/Sfera/Services/Cleaner/CleanerPolicy.swift
        Sources/Sfera/Services/Cleaner/CleanerSchedule.swift
        Sources/Sfera/Services/Uninstall/UninstallerSupport.swift
        Sources/Sfera/Services/ManagedDownloads/WhatsAppDownloadSupport.swift
        Sources/Sfera/Core/SecureInputSupport.swift
        Sources/Sfera/Services/EdgeDock/RecordFile.swift
        Sources/Sfera/Services/EdgeDock/Transfer.swift
        Sources/Sfera/Services/EdgeDock/DashboardRules.swift
        Sources/Sfera/Services/EdgeDock/StateLog.swift
        Tests/*.swift
        build/generated-tests/*.swift
    )
    TEST_OUTPUT_FILE_MAP="$TEST_OBJECT_DIR/output-file-map.json"
    write_swift_output_file_map "$TEST_OUTPUT_FILE_MAP" "$TEST_OBJECT_DIR" "${TEST_SOURCES[@]}"
    echo "▸ Building & running tests against $(basename "$SDK")…"
    swiftc -Onone -incremental -enable-batch-mode -j "$(sysctl -n hw.logicalcpu)" \
        -module-name SferaTests -output-file-map "$TEST_OUTPUT_FILE_MAP" \
        -target "$TARGET" -sdk "$SDK" "${SDK_COMPAT_FLAGS[@]}" \
        "${VM_STATISTICS_COMPAT_FLAGS[@]}" "${TEST_SOURCES[@]}" -o build/metrics-tests
    test_status=0
    ./build/metrics-tests "${TEST_ARGS[@]}" || test_status=$?
    if (( ${#TEST_ARGS} == 0 )); then
        ./Tests/PreferenceCleanupTests.sh || test_status=1
        ./Tests/UninstallSpacesTests.sh || test_status=1
        ./Tests/DeveloperInstallIsolationTests.sh || test_status=1
    fi
    discard_test_preferences || test_status=1
    exit $test_status
fi

echo "▸ Compiling ($BUILD_CONFIGURATION) against $(basename "$SDK")…"
APP_SOURCES=(Sources/Sfera/**/*.swift)
if (( ! DEV )); then
    # A release starts from an empty build directory, so nothing an earlier
    # build left behind (an old icon catalog, a staged bundle) can reach it.
    # Only the compiler's incremental records stay: they rebuild whatever
    # changed since, and a fresh checkout has none.
    find build -mindepth 1 -maxdepth 1 ! -name objects -exec rm -rf {} + 2>/dev/null || true
fi
APP_OBJECT_DIR="build/objects/$EXECUTABLE"
mkdir -p build "$APP_OBJECT_DIR"
APP_OUTPUT_FILE_MAP="$APP_OBJECT_DIR/output-file-map.json"
write_swift_output_file_map "$APP_OUTPUT_FILE_MAP" "$APP_OBJECT_DIR" "${APP_SOURCES[@]}"
# Without -j the driver compiles one file at a time, and without batch mode
# each file's compiler parses the whole module again: a clean release took a
# quarter of an hour. Batches share that work and run on every core, and the
# optimization stays per file, as before.
swiftc "${APP_OPTIMIZATION_FLAGS[@]}" -incremental -enable-batch-mode -j "$(sysctl -n hw.logicalcpu)" \
    -output-file-map "$APP_OUTPUT_FILE_MAP" \
    -target "$TARGET" -sdk "$SDK" "${SDK_COMPAT_FLAGS[@]}" "${VM_STATISTICS_COMPAT_FLAGS[@]}" "${HID_EVENT_SYSTEM_FLAGS[@]}" \
    "${BUILD_VARIANT_FLAGS[@]}" \
    "${APP_SOURCES[@]}" -o "build/$EXECUTABLE"

echo "▸ Compiling Now Playing adapter…"
swiftc -O -target "$TARGET" -sdk "$SDK" "${SDK_COMPAT_FLAGS[@]}" -emit-library \
    -module-name SferaNowPlaying \
    Sources/NowPlayingAdapter/NowPlayingAdapter.swift \
    Sources/NowPlayingAdapter/NowPlayingQueue.swift \
    Sources/NowPlayingAdapter/NowPlayingSelection.swift \
    Sources/NowPlayingAdapter/NowPlayingCommand.swift \
    Sources/Sfera/Services/Notch/NotchPlaybackSource.swift \
    Sources/Sfera/Services/Notch/NotchPlaybackCommand.swift \
    -o "build/$NOW_PLAYING_ADAPTER"

echo "▸ Compiling MCP program…"
swiftc -O -target "$TARGET" -sdk "$SDK" "${SDK_COMPAT_FLAGS[@]}" -module-name SferaMCP \
    Sources/SferaMCP/*.swift -o "build/$MCP_PROGRAM"

echo "▸ Generating app icon…"
swift Tools/MakeIcon.swift build/AppIcon.iconset
xattr -c -r build/AppIcon.iconset build/AppIcon.icns build/MenuBarIcon.png build/MenuBarIcon@2x.png build/BrandMark.png 2>/dev/null || true
ACTOOL_BIN=""  # Sfera has no adaptive icon yet; the .icns is used
ICON_TMP="$(mktemp -d)"
ADAPTIVE_SKIP=""
if [[ -z "$ACTOOL_BIN" ]]; then
    ADAPTIVE_SKIP="actool not found (adaptive icons need Xcode 26+)"
else
    echo "▸ Compiling adaptive icon catalog…"
    # actool crashes on File Provider-synced paths, so compile a local copy.
    ditto "Resources/Brand/AppIcon.icon" "$ICON_TMP/AppIcon.icon"
    # Xcode 27 beta actool requires the --compile target directory to already exist.
    mkdir -p "$ICON_TMP/catalog"
    if "$ACTOOL_BIN" "$ICON_TMP/AppIcon.icon" \
            --compile "$ICON_TMP/catalog" \
            --app-icon AppIcon \
            --platform macosx \
            --target-device mac \
            --minimum-deployment-target 14.0 \
            --enable-on-demand-resources NO \
            --output-partial-info-plist "$ICON_TMP/partial-info.plist" \
            >"$ICON_TMP/actool.log" 2>&1 && [[ -s "$ICON_TMP/catalog/Assets.car" ]]; then
        mv "$ICON_TMP/catalog/Assets.car" build/Assets.car
    else
        ADAPTIVE_SKIP="actool could not compile the catalog"
    fi
fi
if [[ -n "$ADAPTIVE_SKIP" ]]; then
    cp "$ICON_TMP/actool.log" build/actool-failure.log 2>/dev/null || true
    echo "  adaptive icon skipped: $ADAPTIVE_SKIP (Dock falls back to AppIcon.icns)"
fi
echo "▸ Assembling and signing bundle…"
STAGE_TMP="$(mktemp -d)"
STAGE="$STAGE_TMP/$APP_NAME.app"
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources"
cp "build/$EXECUTABLE" "$STAGE/Contents/MacOS/$EXECUTABLE"
cp "build/$MCP_PROGRAM" "$STAGE/Contents/MacOS/$MCP_PROGRAM"
mkdir -p "$STAGE/Contents/Frameworks"
cp "build/$NOW_PLAYING_ADAPTER" "$STAGE/Contents/Frameworks/$NOW_PLAYING_ADAPTER"
cp Resources/now-playing.pl "$STAGE/Contents/Resources/now-playing.pl"
cp Resources/Info.plist "$STAGE/Contents/Info.plist"
cp CHANGELOG.md "$STAGE/Contents/Resources/CHANGELOG.md"
cp format/records.json "$STAGE/Contents/Resources/records.json"
Tools/dashboard-page.sh "$STAGE/Contents/Resources/dashboard.html"
Tools/dashboard-page.sh "$STAGE/Contents/Resources/looks.html" looks
for licence in Resources/Dashboard/fonts/*-OFL.txt; do
    cp "$licence" "$STAGE/Contents/Resources/"
done
cat NOTICE.txt LICENSE > "$STAGE/Contents/Resources/LICENSE.txt"
for lproj in Resources/*.lproj(N); do
    cp -R "$lproj" "$STAGE/Contents/Resources/"
done
if (( DEV )); then
    # A distinct identity so the Developer build installs and runs next to the
    # official app, with its own permissions, preferences and login item.
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $APP_BUNDLE_ID" "$STAGE/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleName $APP_NAME" "$STAGE/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $APP_NAME" "$STAGE/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleExecutable $EXECUTABLE" "$STAGE/Contents/Info.plist"
    # The sfera:// bridge belongs to the installed app alone.
    /usr/libexec/PlistBuddy -c "Delete :CFBundleURLTypes" "$STAGE/Contents/Info.plist"
    # Stamp the source commit + build time so the running dev app shows (in About)
    # exactly which code it was compiled from. Lets you verify it matches HEAD before
    # testing, instead of unknowingly running a stale build. Dev-only; never shipped.
    SHA="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
    [[ -n "$(git status --porcelain 2>/dev/null)" ]] && SHA="$SHA-dirty"
    /usr/libexec/PlistBuddy -c "Add :SferaBuildCommit string '$SHA · $(date '+%Y-%m-%d %H:%M')'" "$STAGE/Contents/Info.plist"
    echo "  stamped dev build: $SHA"
fi
printf 'APPL????' > "$STAGE/Contents/PkgInfo"
cp build/AppIcon.icns "$STAGE/Contents/Resources/AppIcon.icns"
cp build/MenuBarIcon.png build/MenuBarIcon@2x.png build/BrandMark.png "$STAGE/Contents/Resources/"
if [[ -f build/Assets.car ]]; then
    cp build/Assets.car "$STAGE/Contents/Resources/Assets.car"
fi
if [[ -d Resources/Sounds ]]; then
    mkdir -p "$STAGE/Contents/Resources/Sounds"
    cp Resources/Sounds/*.m4a "$STAGE/Contents/Resources/Sounds/"
fi
if [[ -d Resources/Images ]]; then
    mkdir -p "$STAGE/Contents/Resources/Images"
    cp Resources/Images/* "$STAGE/Contents/Resources/Images/"
fi
xattr -c -r "$STAGE" 2>/dev/null || true

# Signing, in order of preference:
#   1. Developer ID Application — the real, Apple-issued identity used for
#      notarized releases. Signed with the hardened runtime (required for
#      notarization), the app's entitlements and a secure timestamp. Gives a
#      stable, team-based designated requirement, so permissions persist across
#      updates AND Gatekeeper shows no "unverified developer" warning.
#   2. "Vorssaint Utils Signing" — the legacy stable self-signed identity, kept
#      as a fallback so contributors without a Developer ID still get a constant
#      designated requirement across their local builds.
#   3. Ad-hoc — fresh clone with no identity at all.
DEVID="$(developer_id_identity)"
codesign_app() {
    local target="$1"
    if [[ -n "$DEVID" ]]; then
        codesign_with_timestamp_retry --force --strip-disallowed-xattrs --options runtime --timestamp \
            --entitlements "$ENTITLEMENTS" --sign "$DEVID" "$target"
    elif legacy_identity_installed; then
        codesign --force --strip-disallowed-xattrs --sign "$LEGACY_IDENTITY" "$target"
    else
        codesign --force --strip-disallowed-xattrs --sign - "$target"
    fi
}

codesign_mcp_program() {
    local target="$1"
    if [[ -n "$DEVID" ]]; then
        codesign_with_timestamp_retry --force --strip-disallowed-xattrs --options runtime --timestamp \
            --identifier "local.valerii.sfera.mcp" --sign "$DEVID" "$target"
    elif legacy_identity_installed; then
        codesign --force --strip-disallowed-xattrs --identifier "local.valerii.sfera.mcp" \
            --sign "$LEGACY_IDENTITY" "$target"
    else
        codesign --force --strip-disallowed-xattrs --identifier "local.valerii.sfera.mcp" --sign - "$target"
    fi
}

codesign_now_playing_adapter() {
    local target="$1"
    if [[ -n "$DEVID" ]]; then
        codesign_with_timestamp_retry --force --strip-disallowed-xattrs --options runtime --timestamp \
            --identifier "$NOW_PLAYING_ADAPTER_ID" --sign "$DEVID" "$target"
    elif legacy_identity_installed; then
        codesign --force --strip-disallowed-xattrs --identifier "$NOW_PLAYING_ADAPTER_ID" \
            --sign "$LEGACY_IDENTITY" "$target"
    else
        codesign --force --strip-disallowed-xattrs --identifier "$NOW_PLAYING_ADAPTER_ID" --sign - "$target"
    fi
}

sign_bundle() {
    local bundle="$1"
    local executable="$bundle/Contents/MacOS/$EXECUTABLE"
    local adapter="$bundle/Contents/Frameworks/$NOW_PLAYING_ADAPTER"

    if [[ -n "$DEVID" ]]; then
        echo "  signing with Developer ID (hardened runtime): $DEVID"
    elif legacy_identity_installed; then
        echo "  signing with legacy self-signed identity: $LEGACY_IDENTITY"
    else
        echo "  signing ad-hoc (no identity installed — run Tools/setup-signing.sh)"
    fi
    [[ -f "$adapter" ]] && codesign_now_playing_adapter "$adapter"
    [[ -f "$bundle/Contents/MacOS/$MCP_PROGRAM" ]] && codesign_mcp_program "$bundle/Contents/MacOS/$MCP_PROGRAM"
    codesign_app "$bundle"

    # If local filesystem metadata invalidates the first signature, sign once
    # more. The installed Developer bundle is signed again after the final copy.
    if ! codesign --verify --deep --strict "$bundle" >/dev/null 2>&1; then
        echo "  re-signing after filesystem metadata settled"
        xattr -c -r "$bundle" 2>/dev/null || true
        [[ -f "$adapter" ]] && codesign_now_playing_adapter "$adapter"
        [[ -f "$bundle/Contents/MacOS/$MCP_PROGRAM" ]] && codesign_mcp_program "$bundle/Contents/MacOS/$MCP_PROGRAM"
        codesign_app "$bundle"
    fi
    [[ -f "$executable" ]] && codesign --verify --strict "$executable"
    [[ -f "$adapter" ]] && codesign --verify --strict "$adapter"
    codesign --verify --deep --strict "$bundle"
}

sign_installed_bundle() {
    local bundle="$1"
    wait_for_install_metadata "$bundle"
    sign_bundle "$bundle"
}

sign_bundle "$STAGE"

process_is_running() {
    local proc="$1"
    if (( ${#proc} > 15 )); then
        pgrep -f "/Contents/MacOS/$proc" >/dev/null 2>&1
    else
        pgrep -x "$proc" >/dev/null 2>&1
    fi
}

stop_process() {
    local proc="$1"
    if (( ${#proc} > 15 )); then
        pkill -f "/Contents/MacOS/$proc" 2>/dev/null || true
    else
        pkill -x "$proc" 2>/dev/null || true
    fi
    for _ in {1..50}; do
        if ! process_is_running "$proc"; then
            return 0
        fi
        sleep 0.1
    done
    echo "✗ $proc is still running — quit it and retry" >&2
    return 1
}

wait_for_install_metadata() {
    local bundle="$1"
    local missing
    for _ in {1..50}; do
        missing=0
        while IFS= read -r file; do
            if ! xattr -p com.apple.provenance "$file" >/dev/null 2>&1; then
                missing=1
                break
            fi
        done < <(find "$bundle/Contents" -type f ! -path "*/_CodeSignature/*")
        if (( missing == 0 )); then
            return 0
        fi
        sleep 0.1
    done
}

# Installed development builds only need the copy in /Applications. Retaining
# another app in each checkout pollutes application search with stale builds.
if (( DEV )); then
    for old_bundle in "build/stage/$APP_NAME.app" "build/stage.noindex/$APP_NAME.app"; do
        if [[ -d "$old_bundle" ]]; then
            /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
                -u "$PWD/$old_bundle" >/dev/null 2>&1 || true
            rm -rf "$old_bundle"
        fi
    done
fi

if (( !DEV || !INSTALL )); then
    STAGE_DIRECTORY="build/stage"
    (( DEV )) && STAGE_DIRECTORY="build/stage.noindex"
    mkdir -p "$STAGE_DIRECTORY"
    BUILD_STAGE="$STAGE_DIRECTORY/$APP_NAME.app"
    rm -rf "$BUILD_STAGE"
    ditto --noextattr --noqtn "$STAGE" "$BUILD_STAGE"
    xattr -c -r "$BUILD_STAGE" 2>/dev/null || true
    if ! codesign --verify --deep --strict "$BUILD_STAGE" >/dev/null 2>&1; then
        if xattr -lr "$BUILD_STAGE" 2>/dev/null | grep -Eq 'com\.apple\.(FinderInfo|ResourceFork|provenance|fileprovider)'; then
            echo "  staging copy has local filesystem metadata; temp bundle was verified"
        else
            codesign --verify --deep --strict "$BUILD_STAGE"
        fi
    fi
    echo "✓ Bundle ready: $BUILD_STAGE"
fi

if (( INSTALL )); then
    echo "▸ Installing into /Applications…"
    stop_process "$EXECUTABLE"
    INSTALL_DEST="/Applications/$APP_NAME.app"
    rm -rf "$INSTALL_DEST"
    ditto --noextattr --noqtn "$STAGE" "$INSTALL_DEST"
    sign_installed_bundle "$INSTALL_DEST"
    echo "✓ Installed: $INSTALL_DEST"
fi
