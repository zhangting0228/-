import Photos
import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case organize = "整理"
    case videos = "视频"
    case pending = "待删除"
    case profile = "我的"

    var id: Self { self }

    var icon: String {
        switch self {
        case .organize: "hand.draw.fill"
        case .videos: "play.rectangle.fill"
        case .pending: "trash.fill"
        case .profile: "person.crop.circle.fill"
        }
    }
}

enum MediaScope: Equatable {
    case all
    case videos

    var title: String {
        switch self {
        case .all: "整理"
        case .videos: "视频"
        }
    }

    var subtitle: String {
        switch self {
        case .all: "全部照片与视频"
        case .videos: "全部视频"
        }
    }
}

enum OrganizerMediaFilter: String, CaseIterable, Identifiable {
    case all
    case photos
    case videos
    case screenshots
    case livePhotos

    var id: Self { self }

    var title: String {
        switch self {
        case .all: "全部"
        case .photos: "照片"
        case .videos: "视频"
        case .screenshots: "截图"
        case .livePhotos: "Live Photo"
        }
    }

    var icon: String {
        switch self {
        case .all: "photo.on.rectangle.angled"
        case .photos: "photo.fill"
        case .videos: "play.rectangle.fill"
        case .screenshots: "iphone"
        case .livePhotos: "livephoto"
        }
    }

    func matches(_ asset: PHAsset) -> Bool {
        switch self {
        case .all:
            true
        case .photos:
            asset.mediaType == .image
        case .videos:
            asset.mediaType == .video
        case .screenshots:
            asset.mediaType == .image && asset.mediaSubtypes.contains(.photoScreenshot)
        case .livePhotos:
            asset.mediaType == .image && asset.mediaSubtypes.contains(.photoLive)
        }
    }
}

enum OrganizerSortOrder: String, CaseIterable, Identifiable {
    case random
    case newest
    case oldest

    var id: Self { self }

    var title: String {
        switch self {
        case .random: "随机"
        case .newest: "从新到旧"
        case .oldest: "从旧到新"
        }
    }

    var icon: String {
        switch self {
        case .random: "shuffle"
        case .newest: "arrow.down"
        case .oldest: "arrow.up"
        }
    }
}

enum OrganizerDisplayRange: String, CaseIterable, Identifiable {
    case unreviewed
    case all

    var id: Self { self }

    var title: String {
        switch self {
        case .unreviewed: "只展示未整理"
        case .all: "全部"
        }
    }

    var icon: String {
        switch self {
        case .unreviewed: "tray.full.fill"
        case .all: "lock.open.fill"
        }
    }
}

struct AmbientTone: Equatable {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat

    static let cocoa = AmbientTone(red: 0.19, green: 0.09, blue: 0.06)

    var color: Color {
        Color(red: red, green: green, blue: blue)
    }
}

enum LastLibraryAction {
    case pending(localIdentifier: String, wasPending: Bool, wasReviewed: Bool)
    case favorite(localIdentifier: String, previousValue: Bool, wasReviewed: Bool)
}
