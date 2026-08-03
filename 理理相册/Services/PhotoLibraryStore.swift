import AVFoundation
import Combine
import Photos
import SwiftUI
import UIKit

@MainActor
final class PhotoLibraryStore: NSObject, ObservableObject {
    @Published private(set) var authorizationStatus: PHAuthorizationStatus
    @Published private(set) var allAssets: [PHAsset] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var pendingDeletionIDs: Set<String>
    @Published private(set) var reviewedIDs: Set<String>
    @Published private(set) var libraryRevision = 0

    private let pendingKey = "pendingDeletionAssetIDs"
    private let reviewedKey = "reviewedAssetIDs"
    private let imageManager = PHCachingImageManager()

    override init() {
        authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        pendingDeletionIDs = Set(UserDefaults.standard.stringArray(forKey: pendingKey) ?? [])
        reviewedIDs = Set(UserDefaults.standard.stringArray(forKey: reviewedKey) ?? [])
        super.init()
        PHPhotoLibrary.shared().register(self)

        if canReadLibrary {
            Task { await reload() }
        }
    }

    deinit {
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    var canReadLibrary: Bool {
        authorizationStatus == .authorized || authorizationStatus == .limited
    }

    var pendingAssets: [PHAsset] {
        allAssets.filter { pendingDeletionIDs.contains($0.localIdentifier) }
    }

    var videoAssets: [PHAsset] {
        allAssets.filter { $0.mediaType == .video }
    }

    var reviewedCount: Int {
        reviewedIDs.intersection(Set(allAssets.map(\.localIdentifier))).count
    }

    func requestAccess() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        authorizationStatus = status
        if canReadLibrary {
            await reload()
        }
    }

    func reload() async {
        guard canReadLibrary else { return }
        isLoading = true
        errorMessage = nil

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(with: options)
        var values: [PHAsset] = []
        values.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            values.append(asset)
        }

        allAssets = values
        libraryRevision &+= 1
        let validIDs = Set(values.map(\.localIdentifier))
        pendingDeletionIDs.formIntersection(validIDs)
        reviewedIDs.formIntersection(validIDs)
        persist()
        isLoading = false
    }

    func markReviewed(_ asset: PHAsset) {
        reviewedIDs.insert(asset.localIdentifier)
        persist()
    }

    func isReviewed(_ asset: PHAsset) -> Bool {
        reviewedIDs.contains(asset.localIdentifier)
    }

    func unmarkReviewed(localIdentifier: String) {
        reviewedIDs.remove(localIdentifier)
        persist()
    }

    func addToPending(_ asset: PHAsset) {
        pendingDeletionIDs.insert(asset.localIdentifier)
        markReviewed(asset)
        persist()
    }

    func removeFromPending(_ asset: PHAsset) {
        pendingDeletionIDs.remove(asset.localIdentifier)
        persist()
    }

    func removeFromPending(localIdentifier: String) {
        pendingDeletionIDs.remove(localIdentifier)
        persist()
    }

    func setFavorite(_ asset: PHAsset, value: Bool) async throws {
        try await performChanges {
            let request = PHAssetChangeRequest(for: asset)
            request.isFavorite = value
        }
        markReviewed(asset)
        await reload()
    }

    func deleteAssets(localIdentifiers: Set<String>) async throws {
        let assets = allAssets.filter { localIdentifiers.contains($0.localIdentifier) }
        guard !assets.isEmpty else { return }

        try await performChanges {
            PHAssetChangeRequest.deleteAssets(assets as NSArray)
        }

        pendingDeletionIDs.subtract(assets.map(\.localIdentifier))
        persist()
        await reload()
    }

    func thumbnail(
        for asset: PHAsset,
        targetSize: CGSize,
        contentMode: PHImageContentMode = .aspectFill,
        deliveryMode: PHImageRequestOptionsDeliveryMode = .opportunistic
    ) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = deliveryMode
            options.resizeMode = deliveryMode == .highQualityFormat ? .exact : .fast
            options.isNetworkAccessAllowed = true

            var resumed = false
            imageManager.requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: contentMode,
                options: options
            ) { image, info in
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if !isDegraded, !resumed {
                    resumed = true
                    continuation.resume(returning: image)
                }
            }
        }
    }

    func playerItem(for asset: PHAsset) async -> AVPlayerItem? {
        await withCheckedContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.deliveryMode = .automatic
            options.isNetworkAccessAllowed = true
            imageManager.requestPlayerItem(forVideo: asset, options: options) { item, _ in
                continuation.resume(returning: item)
            }
        }
    }

    func preheatImages(
        for assets: [PHAsset],
        targetSize: CGSize,
        contentMode: PHImageContentMode = .aspectFit
    ) {
        guard !assets.isEmpty else { return }
        let options = PHImageRequestOptions()
        options.deliveryMode = .fastFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        imageManager.startCachingImages(
            for: assets,
            targetSize: targetSize,
            contentMode: contentMode,
            options: options
        )
    }

    private func performChanges(_ changes: @escaping () -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges(changes) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume(returning: ())
                } else {
                    continuation.resume(
                        throwing: NSError(
                            domain: "LiliAlbum.PhotoLibrary",
                            code: 1,
                            userInfo: [NSLocalizedDescriptionKey: "照片图库未能完成这项操作。"]
                        )
                    )
                }
            }
        }
    }

    private func persist() {
        UserDefaults.standard.set(Array(pendingDeletionIDs), forKey: pendingKey)
        UserDefaults.standard.set(Array(reviewedIDs), forKey: reviewedKey)
    }
}

extension PhotoLibraryStore: PHPhotoLibraryChangeObserver {
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in
            await self?.reload()
        }
    }
}
