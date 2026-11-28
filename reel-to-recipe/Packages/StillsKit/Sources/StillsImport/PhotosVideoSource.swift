#if canImport(SwiftData)
import Foundation
import Photos
#if canImport(UIKit)
import UIKit
#endif

/// A video in the Photos library, as plain values.
struct PhotosVideo: Sendable, Equatable {
    var identifier: String
    var creationDate: Date?
    var duration: Double
}

enum PhotosVideoError: Error {
    case assetNotFound
    case noVideoResource
}

/// All PhotoKit access of the import pipeline. Never prompts except `requestAccess()`.
/// `PHAsset` objects never leave this type; callers get identifiers and plain values.
enum PhotosVideoSource {
    static var isAccessGranted: Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        return status == .authorized || status == .limited
    }

    static func requestAccess() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return status == .authorized || status == .limited
    }

    private static func video(from asset: PHAsset) -> PhotosVideo {
        PhotosVideo(identifier: asset.localIdentifier, creationDate: asset.creationDate, duration: asset.duration)
    }

    /// The newest video in the library.
    static func latestVideo() -> PhotosVideo? {
        guard isAccessGranted else { return nil }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        return PHAsset.fetchAssets(with: options).firstObject.map(video(from:))
    }

    /// The first video created after `date`.
    static func firstVideo(createdAfter date: Date) -> PhotosVideo? {
        guard isAccessGranted else { return nil }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "mediaType == %d AND creationDate > %@", PHAssetMediaType.video.rawValue, date as NSDate
        )
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        options.fetchLimit = 1
        return PHAsset.fetchAssets(with: options).firstObject.map(video(from:))
    }

    static func exists(identifier: String) -> Bool {
        guard isAccessGranted else { return false }
        return PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject != nil
    }

    /// Small JPEG preview of a video asset.
    static func thumbnailJPEG(identifier: String, maxDimension: CGFloat) async -> Data? {
        #if canImport(UIKit)
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else { return nil }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        return await withCheckedContinuation { (continuation: CheckedContinuation<Data?, Never>) in
            var resumed = false
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: maxDimension, height: maxDimension),
                contentMode: .aspectFit,
                options: options
            ) { image, info in
                // The handler can fire more than once (degraded image first); take the final one.
                if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: image?.jpegData(compressionQuality: 0.8))
            }
        }
        #else
        return nil
        #endif
    }

    /// Writes the asset's video resource to `directory` and returns the file name
    /// ("video.<ext>"). Allows iCloud downloads.
    static func export(identifier: String, toDirectory directory: URL) async throws -> String {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else {
            throw PhotosVideoError.assetNotFound
        }
        let resources = PHAssetResource.assetResources(for: asset)
        guard let resource = resources.first(where: { $0.type == .video })
            ?? resources.first(where: { $0.type == .fullSizeVideo }) else {
            throw PhotosVideoError.noVideoResource
        }
        var ext = (resource.originalFilename as NSString).pathExtension.lowercased()
        if ext.isEmpty { ext = "mov" }
        let name = "video.\(ext)"
        let destination = directory.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHAssetResourceManager.default().writeData(for: resource, toFile: destination, options: options) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
        return name
    }
}
#endif
