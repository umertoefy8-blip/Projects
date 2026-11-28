#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import StillsCore

/// Keeps the share extension's copy of the "attach next video" default in step with the app's.
public enum SettingsMirror {
    /// The App Group suite named by Info.plist `StillsAppGroupIdentifier`, if configured.
    static func groupDefaults() -> UserDefaults? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: InfoPlistKey.appGroupIdentifier) as? String,
              !id.isEmpty, !id.contains("$(") else { return nil }
        return UserDefaults(suiteName: id)
    }

    /// Copy the current "attach the next video I save" value into the App Group suite.
    /// Call once at launch and whenever the setting changes.
    public static func syncAttachNextSavedVideo() {
        let standard = UserDefaults.standard
        let value = standard.object(forKey: SettingsKey.attachNextSavedVideo) as? Bool
            ?? StillsDefaults.attachNextSavedVideo
        groupDefaults()?.set(value, forKey: SettingsKey.attachNextSavedVideo)
    }

    static func set(attachNextSavedVideo value: Bool) {
        groupDefaults()?.set(value, forKey: SettingsKey.attachNextSavedVideo)
    }
}

/// The Settings tab.
public struct SettingsView: View {
    @AppStorage(SettingsKey.writerPreference) private var writerRaw = WriterPreference.automatic.rawValue
    @AppStorage(SettingsKey.backendURL) private var backendURL = ""
    @AppStorage(SettingsKey.unitSystem) private var unitRaw = UnitSystem.metric.rawValue
    @AppStorage(SettingsKey.attachNextSavedVideo) private var attachNext = StillsDefaults.attachNextSavedVideo

    @State private var backendText = ""
    @State private var backendLoaded = false

    public init() {}

    private var defaultBackend: String {
        (Bundle.main.object(forInfoDictionaryKey: InfoPlistKey.defaultBackendURL) as? String) ?? ""
    }

    private var backendIsValid: Bool {
        Self.isValidBackend(backendText)
    }

    /// Empty is fine (no backend); otherwise it must be an https URL with a host.
    static func isValidBackend(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "https", let host = url.host else { return false }
        return !host.isEmpty
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    public var body: some View {
        Form {
            Section {
                Picker("Write recipes", selection: $writerRaw) {
                    ForEach(WriterPreference.allCases, id: \.rawValue) { p in
                        Text(p.title).tag(p.rawValue)
                    }
                }
                .accessibilityIdentifier("writerPicker")
                VStack(alignment: .leading, spacing: 6) {
                    Text("Backend address")
                        .font(.subheadline.weight(.semibold))
                    TextField(defaultBackend.isEmpty ? "https://your-backend.example.com" : defaultBackend, text: $backendText)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityLabel("Backend address")
                        .accessibilityIdentifier("backendField")
                    if !backendIsValid {
                        Text("Use an address that starts with https://")
                            .font(.footnote)
                            .foregroundStyle(Color(hex: 0xB3261E))
                    }
                }
                .padding(.vertical, 2)
            } header: {
                Text("Recipe writing")
            } footer: {
                Text("Leave the address empty to write recipes on this iPhone only.")
            }

            Section("Units") {
                Picker("Show amounts in", selection: $unitRaw) {
                    ForEach(UnitSystem.allCases, id: \.rawValue) { s in
                        Text(s.title).tag(s.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                Toggle("Attach the next video I save", isOn: $attachNext)
                    .accessibilityIdentifier("attachNextToggle")
            } footer: {
                Text("When you share a link, Stills picks up the next video you save to Photos and uses it for step photos.")
            }

            Section("Privacy") {
                Text("Listening, reading on-screen text and picking photos happen on this iPhone. With a backend set, only text and a few small frames are sent to write the recipe; nothing is kept.")
                    .font(.subheadline)
                    .foregroundStyle(StillsColor.bodySecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("About") {
                LabeledContent("Version", value: version)
            }
        }
        .scrollContentBackground(.hidden)
        .background(StillsColor.ground.ignoresSafeArea())
        .navigationTitle("Settings")
        .onAppear {
            if !backendLoaded {
                backendText = backendURL
                backendLoaded = true
            }
            SettingsMirror.set(attachNextSavedVideo: attachNext)
        }
        .onChange(of: backendText) { _, newValue in
            if Self.isValidBackend(newValue) {
                backendURL = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        .onChange(of: attachNext) { _, newValue in
            SettingsMirror.set(attachNextSavedVideo: newValue)
        }
    }
}

#Preview("Settings") {
    NavigationStack { SettingsView() }
}
#endif
