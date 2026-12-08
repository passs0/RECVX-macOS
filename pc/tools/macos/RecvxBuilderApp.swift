import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct RecvxBuilderApp: App {
    @StateObject private var model = BuilderModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .frame(minWidth: 540, minHeight: 650)
        }
        .windowResizability(.contentSize)
    }
}

struct ContentView: View {
    @ObservedObject var model: BuilderModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("RECVX macOS Builder")
                    .font(.title2.bold())
                Text("Builds Resident Evil Code: Veronica X using Command Line Tools (no Xcode required).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            GroupBox("Prerequisites") {
                VStack(alignment: .leading, spacing: 8) {
                    StatusRow(label: "Command Line Tools", ok: model.hasClang, detail: model.hasClang ? "Ready" : "Missing")
                    StatusRow(label: "CMake & Ninja", ok: model.hasCmake && model.hasNinja, detail: (model.hasCmake && model.hasNinja) ? "Ready" : "Missing")
                    StatusRow(label: "Decomp Submodule", ok: model.hasDecomp, detail: model.hasDecomp ? "Checked out" : "Will initialize on build")
                    if (!model.hasCmake || !model.hasNinja) && model.hasBrew {
                        HStack {
                            Spacer()
                            Button("Install CMake & Ninja via Homebrew") {
                                model.installBuildTools()
                            }
                            .disabled(model.isBusy)
                        }
                    }
                }
                .padding(6)
            }

            GroupBox("Game & Output") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Disc ISO:")
                            .frame(width: 72, alignment: .leading)
                        Text(model.isoPath.isEmpty ? "Optional — pick SLUS-20184 .iso or choose on launch" : model.isoPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(model.isoPath.isEmpty ? .secondary : .primary)
                        Spacer()
                        Button("Choose ISO…") { model.pickISO() }
                            .disabled(model.isBusy)
                    }
                    if !model.isoPath.isEmpty {
                        Toggle("Bundle ISO inside .app (can delete original ISO afterwards)", isOn: $model.bundleISO)
                            .disabled(model.isBusy)
                    }
                    HStack {
                        Text("Cover Art:")
                            .frame(width: 72, alignment: .leading)
                        Text(model.coverPath.isEmpty ? "Default bundled icon" : model.coverPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(model.coverPath.isEmpty ? .secondary : .primary)
                        Spacer()
                        Button("Choose Art…") { model.pickCover() }
                            .disabled(model.isBusy)
                    }
                    HStack {
                        Text("Install to:")
                            .frame(width: 72, alignment: .leading)
                        Text(model.outputDir)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button("Choose Folder…") { model.pickOutputDir() }
                            .disabled(model.isBusy)
                    }
                }
                .padding(6)
            }

            GroupBox("Graphics & Controls (First-Start Defaults)") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Picker("Resolution", selection: $model.resScale) {
                            Text("Auto").tag(0)
                            Text("2x").tag(2)
                            Text("4x").tag(4)
                            Text("6x").tag(6)
                            Text("8x").tag(8)
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: 220)

                        Spacer()

                        Picker("Anti-Aliasing", selection: $model.antiAliasing) {
                            Text("SMAA").tag(2)
                            Text("FXAA").tag(1)
                            Text("Off").tag(0)
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: 220)
                    }

                    HStack(spacing: 20) {
                        Toggle("Modern Controls & Aim Snap", isOn: $model.modernControls)
                        Toggle("Enhanced Gameplay QoL", isOn: $model.enhancedGameplay)
                    }

                    HStack(spacing: 20) {
                        Toggle("Fullscreen (Game Mode)", isOn: $model.startFullscreen)
                        Toggle("Clean build cache", isOn: $model.cleanAfterBuild)
                    }
                }
                .disabled(model.isBusy)
                .padding(6)
            }

            HStack(spacing: 12) {
                Button(action: { model.buildApp() }) {
                    HStack(spacing: 6) {
                        if model.isBusy {
                            ProgressView().controlSize(.small)
                        }
                        Text(model.isBusy ? "Building…" : "Build App")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isBusy || !model.hasClang || !model.hasCmake || !model.hasNinja)

                if model.appReady {
                    Button("Launch Game") { model.launchGame() }
                    Button("Reveal in Finder") { model.revealApp() }
                }

                Spacer()
                Text(model.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            GroupBox("Build Log") {
                ScrollViewReader { proxy in
                    ScrollView {
                        Text(model.logText.isEmpty ? "Ready to build." : model.logText)
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .id("logBottom")
                    }
                    .frame(height: 165)
                    .onChange(of: model.logText) { _, _ in
                        proxy.scrollTo("logBottom", anchor: .bottom)
                    }
                }
                .padding(4)
            }
        }
        .padding(20)
        .onAppear { model.refreshChecks() }
    }
}

struct StatusRow: View {
    let label: String
    let ok: Bool
    let detail: String

    var body: some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(ok ? .green : .orange)
            Text(label)
            Spacer()
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

@MainActor
final class BuilderModel: ObservableObject {
    @Published var hasClang = false
    @Published var hasCmake = false
    @Published var hasNinja = false
    @Published var hasBrew = false
    @Published var hasDecomp = false
    @Published var isBusy = false
    @Published var appReady = false
    @Published var cleanAfterBuild = true
    @Published var bundleISO = true
    @Published var resScale = 4
    @Published var antiAliasing = 2
    @Published var modernControls = false
    @Published var enhancedGameplay = false
    @Published var startFullscreen = true
    @Published var isoPath = ""
    @Published var coverPath = ""
    @Published var outputDir = "/Applications"
    @Published var statusText = ""
    @Published var logText = ""

    private let repoRoot: String

    init() {
        if let env = ProcessInfo.processInfo.environment["RECVX_REPO_ROOT"], !env.isEmpty {
            repoRoot = env
        } else if let plist = Bundle.main.infoDictionary?["RecvxRepoRoot"] as? String, !plist.isEmpty {
            repoRoot = plist
        } else {
            repoRoot = FileManager.default.currentDirectoryPath
        }
    }

    private var appBundleURL: URL {
        URL(fileURLWithPath: outputDir).appendingPathComponent("Code Veronica X.app")
    }

    private var buildPathEnv: String {
        let current = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        return "/opt/homebrew/bin:/usr/local/bin:\(current)"
    }

    func refreshChecks() {
        hasClang = findTool("clang") != nil
        hasCmake = findTool("cmake") != nil
        hasNinja = findTool("ninja") != nil
        hasBrew = findTool("brew") != nil
        let decompFile = URL(fileURLWithPath: repoRoot).appendingPathComponent("decomp/CMakeLists.txt").path
        let progDir = URL(fileURLWithPath: repoRoot).appendingPathComponent("decomp/src/ps2/veronica/prog").path
        hasDecomp = FileManager.default.fileExists(atPath: decompFile) || FileManager.default.fileExists(atPath: progDir)
        appReady = FileManager.default.fileExists(atPath: appBundleURL.appendingPathComponent("Contents/MacOS/recvx").path)
    }

    func pickISO() {
        let panel = NSOpenPanel()
        panel.title = "Select Resident Evil Code: Veronica X (SLUS-20184) ISO"
        panel.allowedContentTypes = [UTType(filenameExtension: "iso") ?? .data]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            isoPath = url.path
        }
    }

    func pickCover() {
        let panel = NSOpenPanel()
        panel.title = "Choose Cover Art Image (PNG, JPG, ICNS)"
        panel.allowedContentTypes = [.png, .jpeg, .icns, .image]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            coverPath = url.path
        }
    }

    func pickOutputDir() {
        let panel = NSOpenPanel()
        panel.title = "Choose Output Folder for Code Veronica X.app"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            outputDir = url.path
            refreshChecks()
        }
    }

    func installBuildTools() {
        guard !isBusy else { return }
        isBusy = true
        statusText = "Installing cmake & ninja…"
        logText = ""
        Task {
            let ok = await runShell("brew install cmake ninja")
            await MainActor.run {
                self.isBusy = false
                self.refreshChecks()
                self.statusText = ok ? "Tools installed" : "Install failed"
            }
        }
    }

    func buildApp() {
        guard !isBusy else { return }
        isBusy = true
        appReady = false
        logText = ""
        statusText = "Building…"

        Task {
            if !hasDecomp {
                appendLog("==> Initializing git submodules...\n")
                let subOk = await runShell("git submodule update --init --recursive")
                if !subOk {
                    finishBuild(success: false, message: "Submodule init failed")
                    return
                }
            }

            appendLog("==> Configuring CMake (MinSizeRel)...\n")
            let cfgOk = await runShell(
                "cmake -B build-mac -G Ninja -DRECVX_64BIT=ON -DCMAKE_BUILD_TYPE=MinSizeRel"
            )
            if !cfgOk {
                finishBuild(success: false, message: "Configure failed")
                return
            }

            appendLog("==> Building recvx...\n")
            let buildOk = await runShell("cmake --build build-mac --target recvx")
            if !buildOk {
                finishBuild(success: false, message: "Build failed")
                return
            }

            appendLog("==> Packaging \(appBundleURL.path)...\n")
            let pkgOk = packageAppBundle()
            if pkgOk {
                writeInitialConfig()
                if cleanAfterBuild {
                    appendLog("==> Cleaning temporary build-mac directory...\n")
                    let buildDir = URL(fileURLWithPath: repoRoot).appendingPathComponent("build-mac")
                    try? FileManager.default.removeItem(at: buildDir)
                }
            }
            finishBuild(success: pkgOk, message: pkgOk ? "Build complete" : "Packaging failed")
        }
    }

    func launchGame() {
        NSWorkspace.shared.openApplication(at: appBundleURL, configuration: NSWorkspace.OpenConfiguration())
    }

    func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([appBundleURL])
    }

    private func finishBuild(success: Bool, message: String) {
        isBusy = false
        refreshChecks()
        statusText = message
    }

    private func packageAppBundle() -> Bool {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: repoRoot)
        let builtBin = root.appendingPathComponent("build-mac/pc/recvx")
        let licensesDir = root.appendingPathComponent("build-mac/licenses")
        let macOSDir = appBundleURL.appendingPathComponent("Contents/MacOS")
        let resDir = appBundleURL.appendingPathComponent("Contents/Resources")
        let destBin = macOSDir.appendingPathComponent("recvx")

        do {
            try fm.createDirectory(at: macOSDir, withIntermediateDirectories: true)
            try fm.createDirectory(at: resDir, withIntermediateDirectories: true)
            if fm.fileExists(atPath: destBin.path) {
                try fm.removeItem(at: destBin)
            }
            try fm.copyItem(at: builtBin, to: destBin)
        } catch {
            appendLog("Packaging error: \(error.localizedDescription)\n")
            return false
        }

        let stripProc = Process()
        stripProc.executableURL = URL(fileURLWithPath: "/usr/bin/strip")
        stripProc.arguments = ["-rSTx", destBin.path]
        try? stripProc.run()
        stripProc.waitUntilExit()

        let destLicenses = resDir.appendingPathComponent("licenses")
        if fm.fileExists(atPath: licensesDir.path) {
            try? fm.removeItem(at: destLicenses)
            try? fm.copyItem(at: licensesDir, to: destLicenses)
        }

        let destISO = resDir.appendingPathComponent("game.iso")
        if !isoPath.isEmpty && bundleISO {
            appendLog("==> Bundling game.iso into .app...\n")
            do {
                if fm.fileExists(atPath: destISO.path) {
                    try fm.removeItem(at: destISO)
                }
                try fm.copyItem(atPath: isoPath, toPath: destISO.path)
            } catch {
                appendLog("ISO bundling error: \(error.localizedDescription)\n")
                return false
            }
        }

        let defaultCover = root.appendingPathComponent("pc/tools/macos/cover.png")
        let chosenCover = coverPath.isEmpty ? defaultCover : URL(fileURLWithPath: coverPath)
        let icnsDest = resDir.appendingPathComponent("AppIcon.icns")
        let hasIcon = generateIcns(from: chosenCover, to: icnsDest)
        let iconEntry = hasIcon ? "\n    <key>CFBundleIconFile</key>\n    <string>AppIcon</string>" : ""

        let version = readProjectVersion()
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>CFBundleIdentifier</key>
            <string>com.recvx.macos</string>
            <key>CFBundleName</key>
            <string>Code Veronica X</string>
            <key>CFBundleDisplayName</key>
            <string>Code Veronica X</string>
            <key>CFBundleExecutable</key>
            <string>recvx</string>
            <key>CFBundlePackageType</key>
            <string>APPL</string>
            <key>CFBundleShortVersionString</key>
            <string>\(version)</string>
            <key>CFBundleVersion</key>
            <string>\(version)</string>\(iconEntry)
            <key>NSHighResolutionCapable</key>
            <true/>
        </dict>
        </plist>
        """
        try? plist.write(to: appBundleURL.appendingPathComponent("Contents/Info.plist"), atomically: true, encoding: .utf8)

        let signProc = Process()
        signProc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        signProc.arguments = ["-s", "-", "--force", "--deep", appBundleURL.path]
        try? signProc.run()
        signProc.waitUntilExit()
        return true
    }

    private func generateIcns(from source: URL, to outputIcns: URL) -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: source.path) else { return false }
        if source.pathExtension.lowercased() == "icns" {
            try? fm.removeItem(at: outputIcns)
            return (try? fm.copyItem(at: source, to: outputIcns)) != nil
        }

        let tmpDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: tmpDir) }
        try? fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)

        let squarePNG = tmpDir.appendingPathComponent("square.png")
        let iconset = tmpDir.appendingPathComponent("AppIcon.iconset")
        try? fm.createDirectory(at: iconset, withIntermediateDirectories: true)

        func runTool(_ path: String, _ args: [String]) -> Bool {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = args
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return false }
            p.waitUntilExit()
            return p.terminationStatus == 0
        }

        guard runTool("/usr/bin/sips", ["-s", "format", "png", "-z", "1024", "1024", source.path, "--out", squarePNG.path]) else {
            return false
        }
        for size in [16, 32, 64, 128, 256, 512] {
            let s1 = iconset.appendingPathComponent("icon_\(size)x\(size).png").path
            let s2 = iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png").path
            _ = runTool("/usr/bin/sips", ["-z", "\(size)", "\(size)", squarePNG.path, "--out", s1])
            _ = runTool("/usr/bin/sips", ["-z", "\(size * 2)", "\(size * 2)", squarePNG.path, "--out", s2])
        }
        try? fm.removeItem(at: outputIcns)
        return runTool("/usr/bin/iconutil", ["-c", "icns", iconset.path, "-o", outputIcns.path])
    }

    private func writeInitialConfig() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let saveDir = appSupport.appendingPathComponent("RECVX/save")
        let iniURL = saveDir.appendingPathComponent("recvx.ini")
        guard !fm.fileExists(atPath: iniURL.path) else { return }

        try? fm.createDirectory(at: saveDir, withIntermediateDirectories: true)
        var lines: [String] = [
            "scale = \(resScale)",
            "anti_aliasing = \(antiAliasing)",
            "dithering = 2",
            "interpolate = 1",
            "fullscreen = \(startFullscreen ? 1 : 0)",
            "fixed_cam_controls = \(modernControls ? 2 : 0)",
            "tps_pad_controls = \(modernControls ? 1 : 0)",
            "tps_auto_aim = \(modernControls ? 1 : 0)",
            "skip_doors = \(enhancedGameplay ? 1 : 0)",
            "skip_intro = \(enhancedGameplay ? 1 : 0)",
            "quick_knife = \(enhancedGameplay ? 1 : 0)",
            "weapon_shortcuts = \(enhancedGameplay ? 1 : 0)",
            "head_blowoff = \(enhancedGameplay ? 1 : 0)",
            "auto_stairs = \(enhancedGameplay ? 1 : 0)",
            "rifle_stack = \(enhancedGameplay ? 1 : 0)",
            "item_models = \(enhancedGameplay ? 1 : 0)",
            "battle_unlocked = \(enhancedGameplay ? 1 : 0)",
            "difficulty_select = \(enhancedGameplay ? 1 : 0)"
        ]
        if !isoPath.isEmpty && !bundleISO {
            lines.append("iso = \(isoPath)")
        }
        try? (lines.joined(separator: "\n") + "\n").write(to: iniURL, atomically: true, encoding: .utf8)
    }

    private func readProjectVersion() -> String {
        let cmakePath = URL(fileURLWithPath: repoRoot).appendingPathComponent("CMakeLists.txt")
        guard let text = try? String(contentsOf: cmakePath, encoding: .utf8),
              let range = text.range(of: #"project\(recvx_pc VERSION ([0-9.]+)"#, options: .regularExpression) else {
            return "0.8.3"
        }
        let match = String(text[range])
        return match.components(separatedBy: " ").last ?? "0.8.3"
    }

    private func findTool(_ name: String) -> String? {
        for dir in buildPathEnv.split(separator: ":") {
            let path = "\(dir)/\(name)"
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    private func appendLog(_ chunk: String) {
        DispatchQueue.main.async {
            self.logText += chunk
        }
    }

    private func runShell(_ command: String) async -> Bool {
        let rootPath = repoRoot
        let pathEnv = buildPathEnv
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
                proc.arguments = ["-c", command]
                proc.currentDirectoryURL = URL(fileURLWithPath: rootPath)
                var env = ProcessInfo.processInfo.environment
                env["PATH"] = pathEnv
                proc.environment = env

                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = pipe
                pipe.fileHandleForReading.readabilityHandler = { handle in
                    let data = handle.availableData
                    if !data.isEmpty, let str = String(data: data, encoding: .utf8) {
                        Task { @MainActor in
                            self.appendLog(str)
                        }
                    }
                }

                do {
                    try proc.run()
                    proc.waitUntilExit()
                    pipe.fileHandleForReading.readabilityHandler = nil
                    continuation.resume(returning: proc.terminationStatus == 0)
                } catch {
                    pipe.fileHandleForReading.readabilityHandler = nil
                    let msg = "Error: \(error.localizedDescription)\n"
                    Task { @MainActor in
                        self.appendLog(msg)
                    }
                    continuation.resume(returning: false)
                }
            }
        }
    }
}
