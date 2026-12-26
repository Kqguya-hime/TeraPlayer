import AVFoundation
import Observation
import SwiftUI

@MainActor
@Observable
final class PlaybackState {
    var player = AVPlayer()
    var isPlaying = false
    var nowPlayingManager = NowPlayingManager()

    @ObservationIgnored
    var timeObserverToken: Any?

    @ObservationIgnored
    var itemStatusObservation: NSKeyValueObservation?

    var elapsedTime: Double = 0
    var playbackDuration: Double = 0
    var isSeeking = false
}

@MainActor
struct PlaybackTimelineView: View {
    @Bindable var playbackState: PlaybackState
    let isActive: Bool
    let seekPlayback: (Double) -> Void

    var body: some View {
        if isActive {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let playerTime = playbackState.player.currentTime().seconds
                let itemDuration = playbackState.player.currentItem?.duration.seconds ?? 0
                let duration = itemDuration.isFinite && itemDuration > 0
                    ? itemDuration
                    : playbackState.playbackDuration
                let currentTime = playerTime.isFinite && playerTime >= 0
                    ? playerTime
                    : playbackState.elapsedTime

                timelineControls(currentTime: currentTime, duration: duration)
            }
        } else {
            // バックグラウンドではTimelineViewを動かさず、最後の表示値を保持する。
            timelineControls(
                currentTime: playbackState.elapsedTime,
                duration: playbackState.playbackDuration
            )
        }
    }

    private func timelineControls(currentTime: Double, duration: Double) -> some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(
                    get: {
                        playbackState.isSeeking
                            ? playbackState.elapsedTime
                            : currentTime
                    },
                    set: { playbackState.elapsedTime = $0 }
                ),
                in: 0...max(duration, 1),
                onEditingChanged: { isEditing in
                    playbackState.isSeeking = isEditing
                    if !isEditing {
                        seekPlayback(playbackState.elapsedTime)
                    }
                }
            )
            .disabled(duration <= 0)

            HStack {
                Text(formattedTime(
                    playbackState.isSeeking
                        ? playbackState.elapsedTime
                        : currentTime
                ))
                Spacer()
                Text(duration > 0 ? formattedTime(duration) : "--:--")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private func formattedTime(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "--:--" }
        let totalSeconds = Int(max(0, seconds))
        return String(
            format: "%d:%02d",
            totalSeconds / 60,
            totalSeconds % 60
        )
    }
}