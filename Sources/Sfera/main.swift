// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

// Opened while its installer is replacing it: the installer reopens the app.
if UpdateInstallerSupport.installIsRunning(result: UpdateInstallerSupport.resultURL(bundleID: Bundle.main.bundleIdentifier)) {
    exit(0)
}

Defaults.register()
JarvisControl.registerAbsence()

if CommandLine.arguments.contains("--selftest") {
    SelfTest.runAndExit()
}
if CommandLine.arguments.contains("--sensors") {
    SensorDump.runAndExit()
}
if CommandLine.arguments.contains("--uninstall") {
    Uninstaller.runAndExit()
}

#if SFERA_DEVELOPMENT
// A probe mode on its own would otherwise launch the whole app, and TCC kills
// that from a shell whose host app lacks a Bluetooth usage description. The
// commands above come first, so `--selftest` beside a probe mode runs the
// selftest, not the probe.
if NotchPresentationProbe.isRequested(by: CommandLine.arguments) {
    NotchPresentationProbe.runAndExit()
}
#endif

WindowOutline.install()
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
