import SwiftUI
import AVFoundation
import CryptoKit
import UIKit
import ImageIO
import UniformTypeIdentifiers

private enum VisualWallMode: String, CaseIterable, Identifiable {
    case normal = "通常"
    case mostPlayed = "再生回数"
    case recentlyPlayed = "最近再生"

    var id: String { rawValue }
}

private struct VisualWallItem: Identifiable {
    let track: MusicTrack
    let isHighlighted: Bool

    var id: String { track.path }
}

private struct VisualWallRow: Identifiable {
    let index: Int
    let items: [VisualWallItem]

    var id: Int { index }
}

struct VisualWallView: View {
    @Environment(\.dismiss) private var dismiss

    let tracks: [MusicTrack]
    let isOfflineMode: Bool
    let isAppActive: Bool
    let onSelect: (MusicTrack) -> Void

    @State private var mode: VisualWallMode = .normal
    @State private var pendingTrack: MusicTrack?
    @State private var isAddConfirmationPresented = false

    private let tileSpacing: CGFloat = 6
    private let smallTileSize: CGFloat = 88
    private let largeTileSize: CGFloat = 132
    private let service = OpenListService()

    private var sortedTracks: [MusicTrack] {
        tracks.sorted {
            let comparison = $0.title.localizedStandardCompare($1.title)
            if comparison == .orderedSame {
                return $0.path.localizedStandardCompare($1.path) == .orderedAscending
            }
            return comparison == .orderedAscending
        }
    }

    private var highlightedPaths: Set<String> {
        switch mode {
        case .normal:
            return []
        case .mostPlayed:
            return Set(
                tracks
                    .filter { $0.playCount > 0 }
                    .sorted {
                        if $0.playCount != $1.playCount {
                            return $0.playCount > $1.playCount
                        }
                        return $0.title.localizedStandardCompare($1.title) == .orderedAscending
                    }
                    .prefix(30)
                    .map(\.path)
            )
        case .recentlyPlayed:
            return Set(
                tracks
                    .filter { $0.lastPlayed != nil }
                    .sorted {
                        ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast)
                    }
                    .prefix(30)
                    .map(\.path)
            )
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("表示条件", selection: $mode) {
                    ForEach(VisualWallMode.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 10)

                GeometryReader { geometry in
                    let contentWidth = max(0, geometry.size.width - 16)
                    let highlighted = highlightedPaths
                    let items = sortedTracks.map {
                        VisualWallItem(
                            track: $0,
                            isHighlighted: highlighted.contains($0.path)
                        )
                    }
                    let rows = makeRows(items: items, width: contentWidth)

                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: tileSpacing) {
                            ForEach(rows) { row in
                                HStack(alignment: .top, spacing: tileSpacing) {
                                    ForEach(row.items) { item in
                                        VisualWallTile(
                                            track: item.track,
                                            size: item.isHighlighted ? largeTileSize : smallTileSize,
                                            allowRemote: !isOfflineMode,
                                            isAppActive: isAppActive,
                                            remoteURL: {
                                                try await service.getMusicURL(path: item.track.path)
                                            },
                                            onSelect: {
                                                pendingTrack = item.track
                                                isAddConfirmationPresented = true
                                            }
                                        )
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(8)
                    }
                }
            }
            .navigationTitle("ビジュアルウォール")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") {
                        dismiss()
                    }
                }
            }
            .confirmationDialog(
                "「\(pendingTrack?.title ?? "")」",
                isPresented: $isAddConfirmationPresented,
                titleVisibility: .visible
            ) {
                if let pendingTrack {
                    Button("再生キューの最後尾に追加") {
                        onSelect(pendingTrack)
                        self.pendingTrack = nil
                    }
                }
                Button("キャンセル", role: .cancel) {
                    pendingTrack = nil
                }
            } message: {
                Text("この楽曲を再生キューの最後尾に追加します。")
            }
            .overlay {
                if tracks.isEmpty {
                    ContentUnavailableView(
                        "楽曲がありません",
                        systemImage: "music.note",
                        description: Text("ライブラリに登録された楽曲がここに表示されます。")
                    )
                }
            }
        }
    }

    private func makeRows(
        items: [VisualWallItem],
        width: CGFloat
    ) -> [VisualWallRow] {
        guard width > 0 else { return [] }

        var result: [VisualWallRow] = []
        var currentItems: [VisualWallItem] = []
        var usedWidth: CGFloat = 0

        for item in items {
            let size = item.isHighlighted ? largeTileSize : smallTileSize
            let requiredWidth = currentItems.isEmpty ? size : tileSpacing + size

            if !currentItems.isEmpty && usedWidth + requiredWidth > width {
                result.append(VisualWallRow(index: result.count, items: currentItems))
                currentItems = []
                usedWidth = 0
            }

            let nextWidth = currentItems.isEmpty ? size : tileSpacing + size
            currentItems.append(item)
            usedWidth += nextWidth
        }

        if !currentItems.isEmpty {
            result.append(VisualWallRow(index: result.count, items: currentItems))
        }

        return result
    }
}

private struct VisualWallTile: View {
    let track: MusicTrack
    let size: CGFloat
    let allowRemote: Bool
    let isAppActive: Bool
    let remoteURL: () async throws -> URL
    let onSelect: () -> Void

    @State private var artwork: UIImage?
    @State private var isLoading = true

    var body: some View {
        Button(action: onSelect) {
            ZStack {
                if let artwork {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size, height: size)
                        .clipped()
                } else {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Color(uiColor: .secondarySystemBackground))

                    if isLoading {
                        ProgressView()
                    } else {
                        Text(track.title)
                            .font(.caption)
                            .fontWeight(.medium)
                            .multilineTextAlignment(.center)
                            .lineLimit(5)
                            .padding(7)
                            .foregroundStyle(.primary)
                    }
                }

            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(track.title)
        .task(id: "\(track.path)|\(allowRemote)|\(isAppActive)") {
            guard isAppActive else {
                isLoading = false
                return
            }
            isLoading = true
            let loadedArtwork = await ArtworkCache.shared.image(
                for: track,
                allowRemote: allowRemote,
                remoteURL: remoteURL
            )
            guard !Task.isCancelled else { return }
            artwork = loadedArtwork
            isLoading = false
        }
    }
}

struct TrackArtworkView: View {
    let track: MusicTrack
    let fallbackTitle: String
    let size: CGFloat
    var cornerRadius: CGFloat = 9
    var allowRemote: Bool = true
    let remoteURL: () async throws -> URL

    @State private var artwork: UIImage?
    @State private var isLoading = true

    var body: some View {
        ZStack {
            if let artwork {
                Image(uiImage: artwork)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipped()
            } else {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color(uiColor: .secondarySystemBackground))

                if isLoading {
                    ProgressView()
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "music.note")
                            .font(.system(size: size * 0.28))
                        Text(fallbackTitle)
                            .font(.caption)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                    }
                    .foregroundStyle(.secondary)
                    .padding(8)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .task(id: "\(track.path)|\(allowRemote)") {
            isLoading = true
            artwork = await ArtworkCache.shared.image(
                for: track,
                allowRemote: allowRemote,
                remoteURL: remoteURL
            )
            isLoading = false
        }
    }
}

@MainActor
final class ArtworkCache {
    static let shared = ArtworkCache()

    private let memoryCache = NSCache<NSString, UIImage>()
    private let fileManager = FileManager.default
    private var cachedCacheDirectory: URL?
    private var recentFailures: [String: Date] = [:]

    private let requestTimeout: UInt64 = 5_000_000_000
    private let failureRetryInterval: TimeInterval = 10 * 60
    private let missingCacheLifetime: TimeInterval = 24 * 60 * 60

    func image(
        for track: MusicTrack,
        allowRemote: Bool = true,
        remoteURL: @escaping () async throws -> URL
    ) async -> UIImage? {
        let key = cacheKey(for: track.path)

        if let cached = memoryCache.object(forKey: key as NSString) {
            return cached
        }

        do {
            let directory = try cacheDirectory()
            let imageURL = directory.appendingPathComponent(key + ".jpg")
            let missingURL = directory.appendingPathComponent(key + ".missing")
            let failedURL = directory.appendingPathComponent(key + ".failed")

            if fileManager.fileExists(atPath: imageURL.path),
               let data = await readData(from: imageURL),
               let image = UIImage(data: data) {
                memoryCache.setObject(image, forKey: key as NSString)
                return image
            }

            if fileManager.fileExists(atPath: missingURL.path),
               let attributes = try? fileManager.attributesOfItem(atPath: missingURL.path),
               let modifiedAt = attributes[.modificationDate] as? Date,
               Date().timeIntervalSince(modifiedAt) < missingCacheLifetime {
                return nil
            }

            // 通信失敗は「画像なし」と区別し、アプリ再起動後も10分間は再試行を抑制する。
            if let attributes = try? fileManager.attributesOfItem(atPath: failedURL.path),
               let failedAt = attributes[.modificationDate] as? Date,
               Date().timeIntervalSince(failedAt) < failureRetryInterval {
                return nil
            }
            if let failedAt = recentFailures[key],
               Date().timeIntervalSince(failedAt) < failureRetryInterval {
                return nil
            }

            let sourceURL: URL
            if track.isDownloaded, let localFileName = track.localFileName {
                let localURL = try OfflineMusicStore().localURL(for: localFileName)
                if fileManager.fileExists(atPath: localURL.path) {
                    sourceURL = localURL
                } else {
                    // オフライン時はローカルファイルがなければ通信しない。
                    guard allowRemote else { return nil }
                    sourceURL = try await remoteURL()
                }
            } else {
                // オフライン時は未保存楽曲のURLを取得しない。
                guard allowRemote else { return nil }
                sourceURL = try await remoteURL()
            }

            let artworkData = try await loadArtworkData(from: sourceURL)
            guard let artworkData else {
                // メタデータに画像が存在しないことを確認できた場合だけ記録する。
                try Data().write(to: missingURL, options: .atomic)
                try? fileManager.removeItem(at: failedURL)
                recentFailures.removeValue(forKey: key)
                return nil
            }

            guard let thumbnailData = await makeThumbnailData(from: artworkData),
                  let thumbnail = UIImage(data: thumbnailData) else {
                recentFailures[key] = Date()
                try? Data().write(to: failedURL, options: .atomic)
                return nil
            }

            await writeData(thumbnailData, to: imageURL)
            try? fileManager.removeItem(at: missingURL)
            try? fileManager.removeItem(at: failedURL)
            recentFailures.removeValue(forKey: key)
            memoryCache.setObject(thumbnail, forKey: key as NSString)
            return thumbnail
        } catch is CancellationError {
            return nil
        } catch {
            recentFailures[key] = Date()
            if let directory = try? cacheDirectory() {
                let failedURL = directory.appendingPathComponent(key + ".failed")
                try? Data().write(to: failedURL, options: .atomic)
            }
            AppLogger.debug("アルバムアート取得失敗（\(track.title)）: \(error.localizedDescription)")
            return nil
        }
    }

    // AVAssetの読み込み自体を5秒でキャンセルする。
    private func loadArtworkData(from url: URL) async throws -> Data? {
        let timeout = requestTimeout
        return try await withThrowingTaskGroup(of: Data?.self) { group in
            group.addTask {
                let asset = AVURLAsset(url: url)
                return try await withTaskCancellationHandler {
                    let metadata = try await asset.load(.commonMetadata)
                    guard let artworkItem = metadata.first(where: {
                        $0.commonKey == .commonKeyArtwork
                    }) else {
                        return nil
                    }
                    return try await artworkItem.load(.dataValue)
                } onCancel: {
                    asset.cancelLoading()
                }
            }

            group.addTask {
                try await Task.sleep(nanoseconds: timeout)
                throw URLError(.timedOut)
            }

            let result = try await group.next() ?? nil
            group.cancelAll()
            return result
        }
    }

    private func cacheDirectory() throws -> URL {
        if let cachedCacheDirectory {
            return cachedCacheDirectory
        }

        let supportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = supportURL.appendingPathComponent("ArtworkCache", isDirectory: true)
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        cachedCacheDirectory = directory
        return directory
    }

    private func cacheKey(for path: String) -> String {
        SHA256.hash(data: Data(path.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    // ディスクI/Oと画像デコード・縮小・JPEG化をメインスレッドから分離する。
    private func readData(from url: URL) async -> Data? {
        await Task.detached(priority: .utility) {
            try? Data(contentsOf: url)
        }.value
    }

    private func writeData(_ data: Data, to url: URL) async {
        await Task.detached(priority: .utility) {
            try? data.write(to: url, options: .atomic)
        }.value
    }

    private func makeThumbnailData(from data: Data) async -> Data? {
        await Task.detached(priority: .utility) {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
                return nil
            }

            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 420
            ]

            guard let image = CGImageSourceCreateThumbnailAtIndex(
                source,
                0,
                options as CFDictionary
            ) else {
                return nil
            }

            let output = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(
                output,
                UTType.jpeg.identifier as CFString,
                1,
                nil
            ) else {
                return nil
            }

            CGImageDestinationAddImage(destination, image, [
                kCGImageDestinationLossyCompressionQuality: 0.84
            ] as CFDictionary)

            guard CGImageDestinationFinalize(destination) else {
                return nil
            }

            return output as Data
        }.value
    }
}
