//
// File: DigiScope/StartupRole.swift
// Description: How an iPhone chooses its role when justScope starts: the "When justScope starts" setting.
//              The operator, verbatim (2026-12-27): "the user should be able to configure the startup procedure, to either
//              use default or ask or use last". Three procedures:
//                Use my default – open as the default role set right under it (Camera or Remote);
//                Ask each time  – the start screen with two large buttons, Camera and Remote;
//                Use the last one – the role it had when it was last used (the behaviour before this setting).
//              Before this, the app silently kept its last role (isRemoteMode) and the only way back was deep in the ⋯
//              menu, so an iPhone used once as remote kept opening as remote ("super poor ui design", operator).
//              Defaults: a new install gets Use my default with Camera; an existing install (one that has a stored role)
//              gets Use the last one, so nothing changes after updating. Migration logged once.
//              Test launches that set -isRemoteMode (device scripts, UI tests) keep that role: the setting is not applied
//              and the start screen never shows. iPad (remote only) and Mac (MacRemote.swift's own choice) are untouched.
//              Every start logs the procedure and the result.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, roleswitch)
// Created: 2026-12-27
//

import SwiftUI

/// The "When justScope starts" procedure (stored as its raw value under `key`), and the default role it may use.
enum StartupRole: String, CaseIterable, Identifiable {
    case useDefault, ask, useLast

    static let key = "startupProcedure"
    /// The default role for Use my default: true opens as remote.
    static let defaultRemoteKey = "startupDefaultRemote"
    var id: String { rawValue }

    var shownName: String {
        switch self {
        case .useDefault: return String(localized: "Use my default", comment: "When justScope starts: open in the default role")
        case .ask: return String(localized: "Ask each time", comment: "When justScope starts: show the start screen")
        case .useLast: return String(localized: "Use the last one", comment: "When justScope starts: open in the role last used")
        }
    }

    /// What to do at start-up, decided once per launch (iPhone only).
    enum Decision: Equatable {
        /// Open in this role (true: remote).
        case open(remote: Bool)
        /// Show the start screen.
        case ask
    }

    /// The stored procedure; nil when it was never set (a new install, or an update from before the setting).
    static var stored: StartupRole? {
        UserDefaults.standard.string(forKey: key).flatMap(StartupRole.init(rawValue:))
    }

    /// True when this launch was given -isRemoteMode on the command line (device scripts and UI tests): their role
    /// wins, so a test never lands on the start screen or in the other role.
    static var roleSetByLaunch: Bool {
        UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)["isRemoteMode"] != nil
    }

    /// Decides the start-up role and says why, for the log. Sets a missing procedure first: an install that already
    /// has a stored role gets Use the last one (no change after an update); a new install gets Use my default, Camera.
    static func decide(lastRoleWasRemote: Bool, hasStoredRole: Bool) -> (Decision, String) {
        if roleSetByLaunch {
            return (.open(remote: lastRoleWasRemote),
                    "role set by the launch (-isRemoteMode \(lastRoleWasRemote ? "YES" : "NO")), procedure not applied")
        }
        var procedure = stored
        var note = ""
        if procedure == nil {
            procedure = hasStoredRole ? .useLast : .useDefault
            UserDefaults.standard.set(procedure?.rawValue, forKey: key)
            note = hasStoredRole ? " (first start with this setting: kept the update's behaviour)" : " (new install default)"
        }
        let defaultRemote = UserDefaults.standard.bool(forKey: defaultRemoteKey)
        switch procedure ?? .useDefault {
        case .useDefault:
            return (.open(remote: defaultRemote),
                    "procedure Use my default (\(defaultRemote ? "Remote" : "Camera"))\(note): opened as \(defaultRemote ? "remote" : "camera")")
        case .ask:
            return (.ask, "procedure Ask each time\(note): start screen shown")
        case .useLast:
            return (.open(remote: lastRoleWasRemote),
                    "procedure Use the last one\(note): opened as \(lastRoleWasRemote ? "remote" : "camera")")
        }
    }
}

/// The start screen for Ask each time: two large choices. Fits a 320 x 693 pt phone in Czech, no scrolling.
struct StartupChooserView: View {
    /// Called with the choice (true: remote).
    let choose: (_ remote: Bool) -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 12)
            Text("How will you use this iPhone?", comment: "Start screen title: camera or remote")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Button { choose(false) } label: {
                choice(title: String(localized: "Camera", comment: "Start screen: this iPhone is the camera phone"),
                       detail: String(localized: "This iPhone takes the photos, on the scope or in your hand."),
                       image: "camera")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("startup.camera")
            Button { choose(true) } label: {
                choice(title: String(localized: "Remote", comment: "Start screen: this iPhone controls another one"),
                       detail: String(localized: "This iPhone controls another iPhone that takes the photos."),
                       image: "iphone.radiowaves.left.and.right")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("startup.remote")
            Text("To stop being asked, change Settings → When justScope starts.")
                .font(.footnote)
                .foregroundStyle(.themeDim)
                .multilineTextAlignment(.center)
            Spacer(minLength: 12)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Rectangle().fill(.themeBackground).ignoresSafeArea())
        .onAppear { CaptureDiagnostics.mark("startup: start screen shown [STARTUP_ASK]") }
    }

    private func choice(title: String, detail: String, image: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: image)
                .font(.title)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title).font(.headline)
                Text(verbatim: detail).font(.subheadline).foregroundStyle(.themeDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.themeText)
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 72)
        .background(.themeText.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
    }
}

/// The setting at the top of the Settings sheet (iPhone only: an iPad is always the remote and a Mac has its own
/// choice). A local setting of this iPhone, not of the camera phone the sheet otherwise shows.
struct StartupRoleSetting: View {
    @AppStorage(StartupRole.key) private var raw = StartupRole.useDefault.rawValue
    @AppStorage(StartupRole.defaultRemoteKey) private var defaultRemote = false

    var body: some View {
        Section {
            Picker(String(localized: "When justScope starts"), selection: Binding(
                get: { StartupRole(rawValue: raw) ?? .useDefault },
                set: { new in
                    CaptureDiagnostics.mark("startup: procedure changed to \(new.rawValue) (Settings)")
                    raw = new.rawValue
                })) {
                ForEach(StartupRole.allCases) { Text(verbatim: $0.shownName).tag($0) }
            }
            .accessibilityIdentifier("settings.startupProcedure")
            if StartupRole(rawValue: raw) == .useDefault {
                Picker(String(localized: "Default role"), selection: Binding(
                    get: { defaultRemote },
                    set: { new in
                        CaptureDiagnostics.mark("startup: default role changed to \(new ? "remote" : "camera") (Settings)")
                        defaultRemote = new
                    })) {
                    Text("Camera", comment: "Default role: camera phone").tag(false)
                    Text("Remote", comment: "Default role: remote").tag(true)
                }
                .accessibilityIdentifier("settings.startupDefaultRole")
            }
        } header: {
            Text("This iPhone", comment: "Settings: section with settings of this iPhone only")
        } footer: {
            Text("The ⋯ menu changes the role for now; this decides how justScope opens next time.")
        }
    }
}
