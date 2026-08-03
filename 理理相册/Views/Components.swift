import AVKit
import Photos
import SwiftUI
import UIKit

private let averageToneContext = CIContext(options: [.workingColorSpace: NSNull()])

enum Palette {
    static let deepCocoa = Color(red: 0.12, green: 0.055, blue: 0.035)
    static let cocoa = Color(red: 0.20, green: 0.10, blue: 0.07)
    static let clay = Color(red: 0.69, green: 0.36, blue: 0.22)
    static let terracotta = Color(red: 0.78, green: 0.36, blue: 0.18)
    static let orange = Color(red: 1.00, green: 0.42, blue: 0.12)
    static let ochre = Color(red: 0.75, green: 0.56, blue: 0.23)
    static let oat = Color(red: 0.91, green: 0.86, blue: 0.77)
    static let sage = Color(red: 0.55, green: 0.62, blue: 0.51)
}

struct AlbumBackdrop: View {
    let tone: AmbientTone

    var body: some View {
        ZStack {
            Palette.deepCocoa
            RadialGradient(
                colors: [
                    tone.color.opacity(0.78),
                    Palette.cocoa.opacity(0.44),
                    Palette.deepCocoa
                ],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 760
            )
            .animation(.easeInOut(duration: 0.65), value: tone)

            LinearGradient(
                colors: [.clear, Palette.deepCocoa.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

struct OrganicCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .background(Palette.cocoa.opacity(0.62), in: RoundedRectangle(cornerRadius: 26))
            .overlay {
                RoundedRectangle(cornerRadius: 26)
                    .stroke(Palette.clay.opacity(0.34), lineWidth: 1)
            }
    }
}

struct PermissionView: View {
    let status: PHAuthorizationStatus
    let requestAccess: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(Palette.clay.opacity(0.24))
                    .frame(width: 104, height: 104)
                Image(systemName: "photo.stack.fill")
                    .font(.system(size: 42, weight: .medium))
                    .foregroundStyle(Palette.orange)
            }

            VStack(spacing: 10) {
                Text("让照片留在你的设备里")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.oat)
                Text(permissionMessage)
                    .font(.system(size: 15, weight: .regular, design: .rounded))
                    .foregroundStyle(Palette.oat.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }

            Button(action: requestAccess) {
                Label("选择照片访问权限", systemImage: "lock.open.fill")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.deepCocoa)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Palette.orange, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(28)
        .frame(maxWidth: 430)
    }

    private var permissionMessage: String {
        if status == .denied || status == .restricted {
            "相册权限当前不可用。请在系统设置中允许访问，所有整理记录都只保存在本机。"
        } else {
            "授权后才能浏览、收藏和删除照片。理理相册不会上传你的照片，也没有广告。"
        }
    }
}

struct AssetImageView: View {
    @EnvironmentObject private var library: PhotoLibraryStore
    let asset: PHAsset
    let contentMode: ContentMode
    var onToneChange: ((AmbientTone) -> Void)?

    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Palette.cocoa.opacity(0.48)
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: contentMode)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.opacity)
                } else {
                    ProgressView()
                        .tint(Palette.orange)
                }
            }
            .task(id: asset.localIdentifier) {
                let scale = UIScreen.main.scale
                let size = CGSize(
                    width: max(proxy.size.width * scale, 600),
                    height: max(proxy.size.height * scale, 600)
                )
                let imageContentMode: PHImageContentMode = contentMode == .fit ? .aspectFit : .aspectFill
                if let loaded = await library.thumbnail(
                    for: asset,
                    targetSize: size,
                    contentMode: imageContentMode,
                    deliveryMode: .highQualityFormat
                ) {
                    guard !Task.isCancelled else { return }
                    image = loaded

                    if let onToneChange {
                        let tone = await Task.detached(priority: .utility) {
                            loaded.averageTone()
                        }.value
                        guard !Task.isCancelled else { return }
                        onToneChange(tone)
                    }
                }
            }
        }
    }
}

struct AssetVideoView: View {
    @EnvironmentObject private var library: PhotoLibraryStore
    let asset: PHAsset
    var onToneChange: ((AmbientTone) -> Void)?

    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            AssetImageView(asset: asset, contentMode: .fit, onToneChange: onToneChange)
            if let player {
                VideoPlayer(player: player)
                    .onAppear {
                        player.isMuted = true
                        player.play()
                    }
                    .onDisappear {
                        player.pause()
                    }
            }
        }
        .task(id: asset.localIdentifier) {
            guard let item = await library.playerItem(for: asset) else { return }
            guard !Task.isCancelled else { return }
            let newPlayer = AVPlayer(playerItem: item)
            newPlayer.actionAtItemEnd = .pause
            player = newPlayer
            newPlayer.isMuted = true
            newPlayer.play()
        }
    }
}

extension UIImage {
    func averageTone() -> AmbientTone {
        guard let input = CIImage(image: self) else { return .cocoa }
        let extent = input.extent
        let filter = CIFilter(
            name: "CIAreaAverage",
            parameters: [
                kCIInputImageKey: input,
                kCIInputExtentKey: CIVector(cgRect: extent)
            ]
        )
        guard let output = filter?.outputImage else { return .cocoa }

        var bitmap = [UInt8](repeating: 0, count: 4)
        averageToneContext.render(
            output,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: nil
        )

        let blend: CGFloat = 0.52
        let red = CGFloat(bitmap[0]) / 255
        let green = CGFloat(bitmap[1]) / 255
        let blue = CGFloat(bitmap[2]) / 255
        return AmbientTone(
            red: min(0.62, max(0.10, red * blend)),
            green: min(0.46, max(0.05, green * blend)),
            blue: min(0.38, max(0.04, blue * blend))
        )
    }
}

extension PHAsset {
    var displayDate: String {
        guard let creationDate else { return "日期未知" }
        return creationDate.formatted(
            Date.FormatStyle()
                .year()
                .month(.wide)
                .day()
                .locale(Locale(identifier: "zh_CN"))
        )
    }

    var relativeDate: String {
        guard let creationDate else { return "照片" }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.unitsStyle = .full
        return formatter.localizedString(for: creationDate, relativeTo: Date())
    }

    var detailText: String {
        let pixels = "\(pixelWidth) × \(pixelHeight)"
        guard mediaType == .video else { return pixels }
        let totalSeconds = Int(duration.rounded())
        return String(format: "%d:%02d · %@", totalSeconds / 60, totalSeconds % 60, pixels)
    }
}
