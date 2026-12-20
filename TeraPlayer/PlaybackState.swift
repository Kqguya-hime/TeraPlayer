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

    var elapsedTime: Double = 0
    var playbackDuration: Double = 0
    var isSeeking = false
}

@MainActor
struct PlaybackTimelineView: View {
    @Bindable var playbackState: PlaybackState
    let seekPlayback: (Double) -> Void

    var body: some View {
        // TimelineViewで再生タブの表示を毎秒更新する。
        // AVPlayerの現在位置を直接読むため、復帰後も古い状態値に依存しない。
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let playerTime = playbackState.player.currentTime().seconds
            let itemDuration = playbackState.player.currentItem?.duration.seconds ?? 0
            let duration = itemDuration.isFinite && itemDuration > 0
                ? itemDuration
                : playbackState.playbackDuration
            let currentTime = playerTime.isFinite && playerTime >= 0
                ? playerTime
                : playbackState.elapsedTime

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
