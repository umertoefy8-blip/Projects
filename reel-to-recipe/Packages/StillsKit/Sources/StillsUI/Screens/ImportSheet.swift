#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import PhotosUI
import Photos
import CoreTransferable
import UniformTypeIdentifiers
import StillsCore
import StillsData
import StillsImport

/// A movie picked with PhotosPicker, copied to a temporary file.
struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent("picked-\(UUID().uuidString)")
                .appendingPathExtension(ext)
            try FileManager.default.copyItem(at: received.file, to: dest)
            return PickedMovie(url: dest)
        }
    }
}

/// "Add a recipe": paste a link, or use a video from Photos or Files.
public struct ImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.importController) private var importController
    @AppStorage(SettingsKey.attachNextSavedVideo) private var attachNext = StillsDefaults.attachNextSavedVideo

    private let onStarted: (UUID) -> Void

    @State private var linkText = ""
    @State private var latest: SavedVideoInfo?
    @State private var latestLoaded = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var showFileImporter = false
    @State private var errorMessage: String?
    @State private var isWorking = false
    @FocusState private var linkFocused: Bool

    /// `onStarted` receives the placeholder recipe's ID after the import begins; the sheet then dismisses itself.
    public init(onStarted: @escaping (UUID) -> Void = { _ in }) {
        self.onStarted = onStarted
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                titleBar
                pasteCard
                linkField
                divider
                videoList
                explainers
                tip
                if let errorMessage {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(StillsColor.warningText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StillsColor.warningBackground))
                        .accessibilityIdentifier("importError")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 34)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(StillsColor.ground.ignoresSafeArea())
        .disabled(isWorking)
        .overlay {
            if isWorking {
                ProgressView().controlSize(.large).tint(StillsColor.accent)
            }
        }
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(22)
        .task {
            latest = await importController?.latestSavedVideoInfo()
            latestLoaded = true
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            loadPicked(item)
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.movie]) { result in
            handleFile(result)
        }
    }

    // MARK: Sections

    private var titleBar: some View {
        HStack {
            Text("Add a recipe")
                .stillsHeading(.title)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
            }
            .buttonStyle(RoundIconButtonStyle())
            .accessibilityLabel("Close")
            .accessibilityIdentifier("closeImport")
        }
    }

    private var pasteCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "link")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(StillsColor.accentText)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StillsColor.accentTint))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Copied a link?")
                    .font(.subheadline.weight(.semibold))
                Text("Paste it in one tap")
                    .font(.footnote)
                    .foregroundStyle(StillsColor.secondaryText)
            }
            Spacer(minLength: 8)
            PasteButton(payloadType: URL.self) { urls in
                guard let url = urls.first else { return }
                linkText = url.absoluteString
                errorMessage = nil
            }
            .labelStyle(.titleOnly)
            .buttonBorderShape(.capsule)
            .tint(StillsColor.ink)
        }
        .padding(12)
        .stillsCard()
    }

    private var linkField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Paste a video link")
                .font(.subheadline.weight(.semibold))
            HStack(spacing: 8) {
                TextField("TikTok, Instagram or YouTube link", text: $linkText)
                    .font(.subheadline)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused($linkFocused)
                    .onSubmit(addLink)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StillsColor.surface))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(StillsColor.fieldBorder, lineWidth: 1))
                    .accessibilityLabel("Video link")
                    .accessibilityIdentifier("linkField")
                Button(action: addLink) {
                    Text("Add")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 48)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(StillsColor.accent))
                }
                .buttonStyle(.plain)
                .opacity(linkText.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
                .disabled(linkText.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("addLinkButton")
            }
        }
    }

    private var divider: some View {
        HStack(spacing: 10) {
            Rectangle().fill(StillsColor.border).frame(height: 1)
            Text("or use a video you saved")
                .font(.footnote)
                .foregroundStyle(StillsColor.secondaryText)
                .fixedSize()
            Rectangle().fill(StillsColor.border).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var videoList: some View {
        VStack(spacing: 0) {
            Button(action: importLatest) {
                HStack(spacing: 12) {
                    PhotoView(data: latest?.thumbnailJPEG, seed: 0)
                        .frame(width: 44, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Latest video in Photos")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(StillsColor.ink)
                        Text(latestSubtitle)
                            .font(.footnote)
                            .foregroundStyle(StillsColor.secondaryText)
                    }
                    Spacer(minLength: 8)
                    chevron
                }
                .padding(12)
                .frame(minHeight: 64)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("latestVideoRow")
            rowDivider
            PhotosPicker(selection: $pickerItem, matching: .videos, photoLibrary: .shared()) {
                simpleRow(icon: "play.rectangle", title: "Choose from Photos")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("choosePhotosRow")
            rowDivider
            Button {
                showFileImporter = true
            } label: {
                simpleRow(icon: "folder", title: "Choose from Files")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("chooseFilesRow")
        }
        .stillsCard()
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var latestSubtitle: String {
        guard let latest else {
            return latestLoaded ? "Tap to allow access to Photos" : "Looking…"
        }
        var parts: [String] = []
        if let date = latest.creationDate {
            parts.append("Saved " + date.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))
        }
        parts.append(StillsFormat.clock(latest.duration))
        return parts.joined(separator: " · ")
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(StillsColor.secondaryText)
            .accessibilityHidden(true)
    }

    private var rowDivider: some View {
        Rectangle().fill(StillsColor.divider).frame(height: 1)
    }

    private func simpleRow(icon: String, title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(StillsColor.ink)
                .frame(width: 44)
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(StillsColor.ink)
            Spacer(minLength: 8)
            chevron
        }
        .padding(12)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }

    private var explainers: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Link only")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(StillsColor.ink)
                Text("Recipe from the caption, plus the cover image.")
                    .font(.footnote)
                    .foregroundStyle(StillsColor.bodySecondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(StillsColor.panel))
            VStack(alignment: .leading, spacing: 6) {
                Text("With the video")
                    .font(.footnote.weight(.bold))
                Text("Adds what’s said and shown, and a photo for every step.")
                    .font(.footnote)
            }
            .foregroundStyle(StillsColor.greenText)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(StillsColor.greenBackground))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var tip: some View {
        Text("**Can’t save the video?** Start Screen Recording from Control Center, play the video, then pick the recording above.")
            .font(.footnote)
            .foregroundStyle(StillsColor.bodySecondary)
    }

    // MARK: Actions

    private func finish(with id: UUID) {
        isWorking = false
        onStarted(id)
        dismiss()
    }

    private func fail(_ message: String) {
        isWorking = false
        errorMessage = message
    }

    private func normalizedURL() -> URL? {
        var text = linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.lowercased().hasPrefix("http://") && !text.lowercased().hasPrefix("https://") {
            text = "https://" + text
        }
        guard let url = URL(string: text), let host = url.host, host.contains(".") else { return nil }
        return url
    }

    private func addLink() {
        guard let controller = importController else {
            fail("Importing isn’t available right now.")
            return
        }
        guard let url = normalizedURL() else {
            fail("That doesn’t look like a link. Paste the video’s share link.")
            return
        }
        errorMessage = nil
        linkFocused = false
        let id = controller.importLink(url, attachNextSavedVideo: attachNext, collectionName: nil)
        finish(with: id)
    }

    private func importLatest() {
        guard let controller = importController else { return }
        errorMessage = nil
        isWorking = true
        Task {
            do {
                let id = try await controller.importLatestSavedVideo()
                finish(with: id)
            } catch {
                fail("Couldn’t use the latest video. Check that Stills may read your Photos, then try again.")
            }
        }
    }

    private func loadPicked(_ item: PhotosPickerItem) {
        guard let controller = importController else { return }
        errorMessage = nil
        isWorking = true
        Task {
            defer { pickerItem = nil }
            do {
                guard let movie = try await item.loadTransferable(type: PickedMovie.self) else {
                    fail("Couldn’t read that video.")
                    return
                }
                defer { try? FileManager.default.removeItem(at: movie.url) }
                let id = try controller.importVideo(at: movie.url, photosLocalIdentifier: item.itemIdentifier, sourceURL: nil)
                finish(with: id)
            } catch {
                fail("Couldn’t read that video.")
            }
        }
    }

    private func handleFile(_ result: Result<URL, Error>) {
        guard let controller = importController else { return }
        switch result {
        case .failure:
            fail("Couldn’t open that file.")
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let id = try controller.importVideo(at: url, photosLocalIdentifier: nil, sourceURL: nil)
                finish(with: id)
            } catch {
                fail("Couldn’t open that file.")
            }
        }
    }
}

#Preview("Import") {
    Color.clear.sheet(isPresented: .constant(true)) { ImportSheet() }
}
#endif
