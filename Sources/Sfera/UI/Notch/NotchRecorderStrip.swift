// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// The island around a camera while a voice note records: the red dot left
/// of the camera, the running time right of it. Either opens the recorder
/// in the side panel.
struct NotchRecorderStrip: View {
    @ObservedObject var service: NotchService
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var recorder = EdgeDockRecorder.shared

    var body: some View {
        let geometry = displayGeometry ?? service.compactActivityGeometry
        let height = geometry.compactActivityContentHeight
        let wing = geometry.compactActivityWingWidth
        let textSize = NotchTimerSupport.stripTextSize(height: height)
        Button { EdgeDockService.shared.openRecorder() } label: {
            HStack(spacing: 0) {
                Circle().fill(Color(red: 1, green: 0.27, blue: 0.23))
                    .frame(width: 9, height: 9)
                    .opacity(recorder.state == .paused ? 0.45 : 1)
                    .padding(.leading, geometry.compactActivityEdgeInset(boxHeight: 9, radius: 4.5))
                    .frame(width: wing, height: height, alignment: .leading)
                Color.clear.frame(width: geometry.compactActivityCameraGap)
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    Text(recorder.clockText(at: context.date))
                        .font(.system(size: textSize, weight: .medium)).monospacedDigit()
                        .foregroundStyle(.white).lineLimit(1).fixedSize()
                }
                .padding(.trailing, geometry.compactActivityEdgeInset(boxHeight: textSize * 0.72, radius: 0))
                .frame(width: wing, height: height, alignment: .trailing)
            }
            .frame(height: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, geometry.compactActivityHorizontalPadding)
        .padding(.top, geometry.compactActivityTopPadding)
    }
}
