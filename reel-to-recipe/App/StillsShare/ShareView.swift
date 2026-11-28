#if canImport(UIKit)
import StillsCore
import SwiftUI

private extension Color {
    static let ground = Color(red: 0xFA / 255, green: 0xF9 / 255, blue: 0xF6 / 255)
    static let surface = Color.white
    static let border = Color(red: 0xE4 / 255, green: 0xDE / 255, blue: 0xD4 / 255)
    static let ink = Color(red: 0x1A / 255, green: 0x17 / 255, blue: 0x14 / 255)
    static let secondaryInk = Color(red: 0x6F / 255, green: 0x67 / 255, blue: 0x5E / 255)
    static let bodySecondary = Color(red: 0x4E / 255, green: 0x47 / 255, blue: 0x3F / 255)
    static let accentText = Color(red: 0xB2 / 255, green: 0x3A / 255, blue: 0x1A / 255)
    static let accent = Color(red: 0xC8 / 255, green: 0x43 / 255, blue: 0x1F / 255)
    static let green = Color(red: 0x2E / 255, green: 0x6A / 255, blue: 0x4F / 255)
    static let greenTint = Color(red: 0xE9 / 255, green: 0xF2 / 255, blue: 0xEC / 255)
    static let greenText = Color(red: 0x1F / 255, green: 0x4D / 255, blue: 0x38 / 255)
}

struct ShareView: View {
    @ObservedObject var model: ShareModel
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.border)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let message = model.errorMessage {
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(Color.accentText)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                    }
                    switch model.loadState {
                    case .loading:
                        ProgressView().frame(maxWidth: .infinity, minHeight: 80)
                    case .empty:
                        Text("Nothing to save from this app.")
                            .font(.body)
                            .foregroundStyle(Color.bodySecondary)
                            .frame(maxWidth: .infinity, minHeight: 80)
                    case .ready:
                        content
                    }
                    Text("Stills never downloads videos from other apps. It only uses the link's public caption and videos you save yourself.")
                        .font(.footnote)
                        .foregroundStyle(Color.secondaryInk)
                }
                .padding(16)
            }
        }
        .background(Color.ground.ignoresSafeArea())
    }

    private var header: some View {
        HStack {
            Button("Cancel", action: onCancel)
                .foregroundStyle(Color.accentText)
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            Spacer()
            Text("Save to Stills")
                .font(.headline)
                .foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: onSave) {
                Text("Save").fontWeight(.semibold)
            }
            .foregroundStyle(model.canSave ? Color.accentText : Color.secondaryInk)
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            .disabled(!model.canSave)
        }
        .padding(.horizontal, 16)
        .background(Color.surface)
    }

    @ViewBuilder private var content: some View {
        previewCard

        Label("We'll read the caption and build the recipe.", systemImage: "checkmark.circle.fill")
            .font(.subheadline)
            .foregroundStyle(Color.greenText)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.greenTint, in: RoundedRectangle(cornerRadius: 12))

        VStack(alignment: .leading, spacing: 8) {
            Text("Want step-by-step photos?")
                .font(.headline)
                .foregroundStyle(Color.ink)
            Text("Photos come from the video itself. Save the video (or screen-record it) in the app you're watching, and Stills attaches it automatically.")
                .font(.subheadline)
                .foregroundStyle(Color.bodySecondary)
            Toggle("Attach the next video I save", isOn: Binding(
                get: { model.attachNext },
                set: { model.setAttachNext($0) }
            ))
            .tint(Color.green)
            .frame(minHeight: 44)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.border))

        TextField("Collection (optional)", text: $model.collectionName)
            .textInputAutocapitalization(.words)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.border))
    }

    @ViewBuilder private var previewCard: some View {
        HStack(alignment: .top, spacing: 12) {
            if let thumb = model.preview?.thumbnailURL {
                AsyncImage(url: thumb) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.border
                }
                .frame(width: 64, height: 86)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                if let caption = model.preview?.caption {
                    Text(caption)
                        .font(.subheadline)
                        .foregroundStyle(Color.ink)
                        .lineLimit(3)
                } else if let text = model.sharedText ?? model.url?.absoluteString {
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(Color.ink)
                        .lineLimit(3)
                } else {
                    Text("Video")
                        .font(.subheadline)
                        .foregroundStyle(Color.ink)
                }
                if let source = sourceLine {
                    Text(source)
                        .font(.footnote)
                        .foregroundStyle(Color.secondaryInk)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.border))
        .accessibilityElement(children: .combine)
    }

    private var sourceLine: String? {
        let platform = model.preview?.platform ?? model.url.map { Platform.detect(from: $0) }
        let name = platform?.displayName
        if let author = model.preview?.authorName {
            let handle = author.hasPrefix("@") ? author : "@" + author
            return [handle, name].compactMap { $0 }.joined(separator: " · ")
        }
        return name
    }
}
#endif
