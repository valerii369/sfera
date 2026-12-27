// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

// One-shot playback commands for the Jarvis bridge: perl runs one of these
// entry points, it sends one command to the system's current Now Playing
// player (the one the media keys reach) and prints one JSON line.
//
// The island's commands go through the watch process to the one recording it
// shows; these need no watch process, so the bridge works while the island
// shows something else. Only this fixed set exists: no argument reaches here.

import Foundation

private func sendGlobal(_ command: Int32, options: [String: Any]? = nil) {
    typealias Send = @convention(c) (Int32, CFDictionary?) -> Bool
    let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY)
    guard let send = function(handle, "MRMediaRemoteSendCommand", as: Send.self) else {
        emit(["sent": false, "error": "MRMediaRemoteSendCommand unavailable"])
        return
    }
    let sent = send(command, options.map { $0 as CFDictionary })
    // The command leaves for the media service asynchronously: a process
    // that exits at once drops it, so wait a moment before perl ends.
    RunLoop.current.run(until: Date().addingTimeInterval(0.4))
    emit(["sent": sent])
}

@_cdecl("sfera_now_playing_play")
public func sferaNowPlayingPlay() { sendGlobal(0) }

@_cdecl("sfera_now_playing_pause")
public func sferaNowPlayingPause() { sendGlobal(1) }

@_cdecl("sfera_now_playing_toggle")
public func sferaNowPlayingToggle() { sendGlobal(2) }

@_cdecl("sfera_now_playing_next")
public func sferaNowPlayingNext() { sendGlobal(4) }

@_cdecl("sfera_now_playing_previous")
public func sferaNowPlayingPrevious() { sendGlobal(5) }

/// Back to the start of the song: a seek to 0, the command the island's
/// scrubber uses.
@_cdecl("sfera_now_playing_restart")
public func sferaNowPlayingRestart() {
    let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY)
    guard let handle, let symbol = dlsym(handle, "kMRMediaRemoteOptionPlaybackPosition"),
          let key = symbol.assumingMemoryBound(to: NSString?.self).pointee as String? else {
        emit(["sent": false, "error": "seek unavailable"])
        return
    }
    sendGlobal(24, options: [key: 0.0])
}
