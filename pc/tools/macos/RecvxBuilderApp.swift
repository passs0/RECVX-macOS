import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct RecvxBuilderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup("RE: Code Veronica X — Mac App Compiler") {
            ContentView()
                .frame(minWidth: 560, idealWidth: 580, maxWidth: 680, minHeight: 620, idealHeight: 720)
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

// MARK: - Build Options

enum RecvxResolutionOption: Int, CaseIterable, Identifiable {
    case auto = 0
    case x2 = 2
    case x4 = 4
    case x6 = 6
    case x8 = 8

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .auto: return "Auto (Match Window)"
        case .x2: return "2× HD (960p)"
        case .x4: return "4× Ultra (4K)"
        case .x6: return "6× Super"
        case .x8: return "8× Maximum"
        }
    }
}

enum RecvxAntiAliasingOption: Int, CaseIterable, Identifiable {
    case smaa = 2
    case fxaa = 1
    case off = 0

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .smaa: return "SMAA (Crisp)"
        case .fxaa: return "FXAA (Soft)"
        case .off: return "Off"
        }
    }
}

// MARK: - ViewModel

@MainActor
final class BuilderModel: ObservableObject {
    @Published var isoURL: URL?
    @Published var bundleISO: Bool = true
    @Published var customCover: URL?
    @Published var outputDir: URL

    @Published var resolution: RecvxResolutionOption = .x4
    @Published var antiAliasing: RecvxAntiAliasingOption = .smaa
    @Published var metalFX: Bool = true
    @Published var metalFrameGen: Bool = true
    @Published var hdrOutput: Bool = false
    @Published var vrrPacing: Bool = true
    @Published var enhancedLighting: Bool = true
    @Published var smootherMotion: Bool = true
    @Published var fullscreen: Bool = true
    @Published var modernControls: Bool = false
    @Published var enhancedGameplay: Bool = false
    @Published var autoInstallDeps: Bool = true
    @Published var cleanBuildAfter: Bool = true

    @Published var isBuilding: Bool = false
    @Published var statusMessage: String = ""
    @Published var errorMessage: String?
    @Published var builtApp: URL?
    @Published var logText: String = ""
    @Published var showLog: Bool = false

    private var currentProcess: Process?
    private var cancelled: Bool = false
    private let repoRoot: URL

    init() {
        if let env = ProcessInfo.processInfo.environment["RECVX_REPO_ROOT"], !env.isEmpty {
            repoRoot = URL(fileURLWithPath: env)
        } else if let plist = Bundle.main.infoDictionary?["RecvxRepoRoot"] as? String, !plist.isEmpty {
            repoRoot = URL(fileURLWithPath: plist)
        } else {
            repoRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        }
        outputDir = Self.defaultOutputDir()
    }

    private static func defaultOutputDir() -> URL {
        let systemApps = URL(fileURLWithPath: "/Applications")
        if FileManager.default.isWritableFile(atPath: systemApps.path) {
            return systemApps
        }
        let userApps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        try? FileManager.default.createDirectory(at: userApps, withIntermediateDirectories: true)
        return userApps
    }

    private var appBundleURL: URL {
        outputDir.appendingPathComponent("Resident Evil Code - Veronica X.app")
    }

    private var buildPathEnv: String {
        let current = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        return "/opt/homebrew/bin:/usr/local/bin:\(current)"
    }

    func pickISO() {
        let panel = NSOpenPanel()
        panel.title = "Select Resident Evil Code: Veronica X (SLUS-20184) ISO"
        panel.allowedContentTypes = [UTType(filenameExtension: "iso") ?? .data]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            isoURL = url
        }
    }

    func pickCover() {
        let panel = NSOpenPanel()
        panel.title = "Choose Cover Art Image (PNG, JPG, ICNS)"
        panel.allowedContentTypes = [.png, .jpeg, .icns, .image]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            customCover = url
        }
    }

    func pickOutputDir() {
        let panel = NSOpenPanel()
        panel.title = "Choose Destination Folder for Resident Evil Code - Veronica X.app"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = outputDir
        if panel.runModal() == .OK, let url = panel.url {
            outputDir = url
        }
    }

    func startBuild() {
        guard !isBuilding else { return }
        isBuilding = true
        cancelled = false
        errorMessage = nil
        builtApp = nil
        logText = ""
        showLog = true
        statusMessage = "Checking build tools…"

        let snapshot = BuildSnapshot(
            repoRoot: repoRoot,
            outputDir: outputDir,
            appBundleURL: appBundleURL,
            isoURL: isoURL,
            bundleISO: bundleISO,
            customCover: customCover,
            resScale: resolution.rawValue,
            antiAliasing: antiAliasing.rawValue,
            metalFX: metalFX,
            metalFrameGen: metalFrameGen,
            hdrOutput: hdrOutput,
            vrrPacing: vrrPacing,
            enhancedLighting: enhancedLighting,
            smootherMotion: smootherMotion,
            fullscreen: fullscreen,
            modernControls: modernControls,
            enhancedGameplay: enhancedGameplay,
            autoInstallDeps: autoInstallDeps,
            cleanBuildAfter: cleanBuildAfter,
            pathEnv: buildPathEnv
        )

        Task {
            do {
                let built = try await runBuild(snapshot: snapshot)
                await MainActor.run {
                    self.isBuilding = false
                    self.currentProcess = nil
                    self.builtApp = built
                    self.statusMessage = "Mac app built successfully!"
                }
            } catch {
                let wasCancelled = await MainActor.run { self.cancelled }
                await MainActor.run {
                    self.isBuilding = false
                    self.currentProcess = nil
                    if wasCancelled {
                        self.statusMessage = "Build cancelled."
                    } else {
                        self.errorMessage = error.localizedDescription
                    }
                }
            }
        }
    }

    func cancelBuild() {
        cancelled = true
        currentProcess?.terminate()
    }

    func launchGame() {
        guard let builtApp else { return }
        NSWorkspace.shared.openApplication(at: builtApp, configuration: NSWorkspace.OpenConfiguration())
    }

    func revealApp() {
        guard let builtApp else { return }
        NSWorkspace.shared.activateFileViewerSelecting([builtApp])
    }

    private func appendLog(_ chunk: String) {
        logText += chunk
    }

    private func setStatus(_ msg: String) {
        statusMessage = msg
    }

    private func runBuild(snapshot: BuildSnapshot) async throws -> URL {
        #if !arch(arm64)
        throw BuilderError.message("This port requires an Apple Silicon Mac (ARM64).")
        #endif

        guard findTool("clang", pathEnv: snapshot.pathEnv) != nil else {
            throw BuilderError.message("Xcode Command Line Tools not found. Run 'xcode-select --install' first.")
        }

        var missing: [String] = []
        for tool in ["git", "cmake", "ninja"] {
            if findTool(tool, pathEnv: snapshot.pathEnv) == nil {
                missing.append(tool)
            }
        }
        if !missing.isEmpty {
            appendLog("Missing build prerequisites: \(missing.joined(separator: ", "))\n")
            guard findTool("brew", pathEnv: snapshot.pathEnv) != nil else {
                throw BuilderError.message("Homebrew is required to install missing dependencies (\(missing.joined(separator: ", "))).")
            }
            if !snapshot.autoInstallDeps {
                throw BuilderError.message("Install dependencies with: brew install cmake ninja")
            }
            setStatus("Installing build tools…")
            appendLog("==> Installing cmake & ninja via Homebrew...\n")
            try await runShell("brew install cmake ninja", repoRoot: snapshot.repoRoot, pathEnv: snapshot.pathEnv)
        }

        let fm = FileManager.default
        let decompFile = snapshot.repoRoot.appendingPathComponent("decomp/CMakeLists.txt").path
        let progDir = snapshot.repoRoot.appendingPathComponent("decomp/src/ps2/veronica/prog").path
        if !fm.fileExists(atPath: decompFile) && !fm.fileExists(atPath: progDir) {
            setStatus("Initializing submodules…")
            appendLog("==> Initializing git submodules...\n")
            try await runShell("git submodule update --init --recursive", repoRoot: snapshot.repoRoot, pathEnv: snapshot.pathEnv)
        }

        setStatus("Configuring CMake…")
        appendLog("==> Configuring CMake (MinSizeRel)...\n")
        try await runShell(
            "cmake -B build-mac -G Ninja -DRECVX_64BIT=ON -DCMAKE_BUILD_TYPE=MinSizeRel",
            repoRoot: snapshot.repoRoot,
            pathEnv: snapshot.pathEnv
        )

        setStatus("Compiling Resident Evil Code: Veronica X…")
        appendLog("==> Building recvx...\n")
        try await runShell("cmake --build build-mac --target recvx", repoRoot: snapshot.repoRoot, pathEnv: snapshot.pathEnv)

        setStatus("Packaging Mac app…")
        appendLog("==> Packaging \(snapshot.appBundleURL.path)...\n")
        try packageAppBundle(snapshot: snapshot)
        writeInitialConfig(snapshot: snapshot)

        if snapshot.cleanBuildAfter {
            appendLog("==> Cleaning temporary build-mac directory...\n")
            let buildDir = snapshot.repoRoot.appendingPathComponent("build-mac")
            try? fm.removeItem(at: buildDir)
        }

        return snapshot.appBundleURL
    }

    private func packageAppBundle(snapshot: BuildSnapshot) throws {
        let fm = FileManager.default
        let root = snapshot.repoRoot
        let builtBin = root.appendingPathComponent("build-mac/pc/recvx")
        let licensesDir = root.appendingPathComponent("build-mac/licenses")
        let appURL = snapshot.appBundleURL
        let macOSDir = appURL.appendingPathComponent("Contents/MacOS")
        let resDir = appURL.appendingPathComponent("Contents/Resources")
        let destBin = macOSDir.appendingPathComponent("recvx")

        try fm.createDirectory(at: macOSDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: resDir, withIntermediateDirectories: true)
        if fm.fileExists(atPath: destBin.path) {
            try fm.removeItem(at: destBin)
        }
        try fm.copyItem(at: builtBin, to: destBin)

        runSyncTool("/usr/bin/strip", ["-rSTx", destBin.path])

        let destLicenses = resDir.appendingPathComponent("licenses")
        if fm.fileExists(atPath: licensesDir.path) {
            try? fm.removeItem(at: destLicenses)
            try? fm.copyItem(at: licensesDir, to: destLicenses)
        }

        let destISO = resDir.appendingPathComponent("game.iso")
        if let iso = snapshot.isoURL, snapshot.bundleISO {
            appendLog("==> Bundling game.iso into .app...\n")
            if fm.fileExists(atPath: destISO.path) {
                try fm.removeItem(at: destISO)
            }
            try fm.copyItem(at: iso, to: destISO)
        }

        let defaultCover = root.appendingPathComponent("pc/tools/macos/cover.png")
        let chosenCover = snapshot.customCover ?? defaultCover
        let icnsDest = resDir.appendingPathComponent("AppIcon.icns")
        let hasIcon = generateIcns(from: chosenCover, to: icnsDest)
        let iconEntry = hasIcon ? "\n    <key>CFBundleIconFile</key>\n    <string>AppIcon</string>" : ""

        let version = readProjectVersion(repoRoot: root)
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>CFBundleIdentifier</key>
            <string>com.recvx.macos</string>
            <key>CFBundleName</key>
            <string>Resident Evil Code: Veronica X</string>
            <key>CFBundleDisplayName</key>
            <string>Resident Evil Code: Veronica X</string>
            <key>CFBundleExecutable</key>
            <string>recvx</string>
            <key>CFBundlePackageType</key>
            <string>APPL</string>
            <key>CFBundleShortVersionString</key>
            <string>\(version)</string>
            <key>CFBundleVersion</key>
            <string>\(version)</string>\(iconEntry)
            <key>LSMinimumSystemVersion</key>
            <string>13.0</string>
            <key>NSHighResolutionCapable</key>
            <true/>
            <key>LSApplicationCategoryType</key>
            <string>public.app-category.games</string>
            <key>LSSupportsGameMode</key>
            <true/>
            <key>GCSupportsGameMode</key>
            <true/>
        </dict>
        </plist>
        """
        try plist.write(to: appURL.appendingPathComponent("Contents/Info.plist"), atomically: true, encoding: .utf8)
        try? Data("APPL????".utf8).write(to: appURL.appendingPathComponent("Contents/PkgInfo"))

        runSyncTool("/usr/bin/codesign", ["-s", "-", "--force", "--deep", appURL.path])
        runSyncTool("/usr/bin/touch", [appURL.path])
        let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
        if fm.fileExists(atPath: lsregister) {
            runSyncTool(lsregister, ["-f", appURL.path])
        }
    }

    @discardableResult
    private func runSyncTool(_ path: String, _ args: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    private func generateIcns(from source: URL, to outputIcns: URL) -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: source.path) else { return false }
        if source.pathExtension.lowercased() == "icns" {
            try? fm.removeItem(at: outputIcns)
            return (try? fm.copyItem(at: source, to: outputIcns)) != nil
        }

        guard let sourceImage = NSImage(contentsOf: source),
              let squirclePNGData = renderMacOSSquirclePNG(from: sourceImage, canvasSize: 1024) else {
            return false
        }

        let tmpDir = fm.temporaryDirectory.appendingPathComponent("recvx_icns_\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tmpDir) }
        try? fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)

        let squarePNG = tmpDir.appendingPathComponent("square.png")
        let iconset = tmpDir.appendingPathComponent("AppIcon.iconset")
        try? fm.createDirectory(at: iconset, withIntermediateDirectories: true)

        do {
            try squirclePNGData.write(to: squarePNG)
        } catch {
            return false
        }

        for size in [16, 32, 64, 128, 256, 512] {
            let s1 = iconset.appendingPathComponent("icon_\(size)x\(size).png").path
            let s2 = iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png").path
            _ = runSyncTool("/usr/bin/sips", ["-z", "\(size)", "\(size)", squarePNG.path, "--out", s1])
            _ = runSyncTool("/usr/bin/sips", ["-z", "\(size * 2)", "\(size * 2)", squarePNG.path, "--out", s2])
        }
        try? fm.removeItem(at: outputIcns)
        return runSyncTool("/usr/bin/iconutil", ["-c", "icns", iconset.path, "-o", outputIcns.path])
    }

    private func renderMacOSSquirclePNG(from image: NSImage, canvasSize: Int) -> Data? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: canvasSize,
            pixelsHigh: canvasSize,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }

        let size = CGFloat(canvasSize)
        let iconExtent = size * (824.0 / 1024.0)
        let origin = (size - iconExtent) / 2.0
        let iconRect = NSRect(x: origin, y: origin, width: iconExtent, height: iconExtent)
        let cornerRadius = iconExtent * 0.225

        NSGraphicsContext.saveGraphicsState()
        guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
            NSGraphicsContext.restoreGraphicsState()
            return nil
        }
        NSGraphicsContext.current = nsCtx
        let cg = nsCtx.cgContext
        cg.interpolationQuality = .high

        // Subtle macOS icon drop shadow
        cg.saveGState()
        cg.setShadow(
            offset: CGSize(width: 0, height: -size * 0.012),
            blur: size * 0.025,
            color: NSColor.black.withAlphaComponent(0.32).cgColor
        )
        let shadowPath = NSBezierPath(roundedRect: iconRect, xRadius: cornerRadius, yRadius: cornerRadius)
        NSColor.black.setFill()
        shadowPath.fill()
        cg.restoreGState()

        // Clip artwork to the macOS squircle and aspect-fill
        cg.saveGState()
        let clipPath = NSBezierPath(roundedRect: iconRect, xRadius: cornerRadius, yRadius: cornerRadius)
        clipPath.addClip()

        let imgSize = image.size
        if imgSize.width > 0 && imgSize.height > 0 {
            let scale = max(iconRect.width / imgSize.width, iconRect.height / imgSize.height)
            let drawW = imgSize.width * scale
            let drawH = imgSize.height * scale
            let drawRect = NSRect(
                x: iconRect.midX - drawW / 2.0,
                y: iconRect.midY - drawH / 2.0,
                width: drawW,
                height: drawH
            )
            image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }

        // Subtle glass inner rim highlight matching macOS 27 squircle styling
        let rimRect = iconRect.insetBy(dx: 1.0, dy: 1.0)
        let rimPath = NSBezierPath(roundedRect: rimRect, xRadius: max(0, cornerRadius - 1.0), yRadius: max(0, cornerRadius - 1.0))
        rimPath.lineWidth = max(1.5, size * 0.002)
        NSColor.white.withAlphaComponent(0.22).setStroke()
        rimPath.stroke()
        cg.restoreGState()

        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    private func writeInitialConfig(snapshot: BuildSnapshot) {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let saveDir = appSupport.appendingPathComponent("RECVX/save")
        let iniURL = saveDir.appendingPathComponent("recvx.ini")
        guard !fm.fileExists(atPath: iniURL.path) else { return }

        try? fm.createDirectory(at: saveDir, withIntermediateDirectories: true)
        var lines: [String] = [
            "scale = \(snapshot.resScale)",
            "anti_aliasing = \(snapshot.antiAliasing)",
            "dithering = 2",
            "metalfx = \(snapshot.metalFX ? 1 : 0)",
            "metal_framegen = \(snapshot.metalFrameGen ? 1 : 0)",
            "hdr = \(snapshot.hdrOutput ? 1 : 0)",
            "vrr = \(snapshot.vrrPacing ? 1 : 0)",
            "aniso = \(snapshot.enhancedLighting ? 4 : 0)",
            "lighting = \(snapshot.enhancedLighting ? 1 : 0)",
            "light_pixel = \(snapshot.enhancedLighting ? 1 : 0)",
            "light_falloff = \(snapshot.enhancedLighting ? 1 : 0)",
            "light_soft = \(snapshot.enhancedLighting ? 1 : 0)",
            "flashlight = \(snapshot.enhancedLighting ? 1 : 0)",
            "flash_shadow = \(snapshot.enhancedLighting ? 1 : 0)",
            "mat_shine = \(snapshot.enhancedLighting ? 1 : 0)",
            "wet = \(snapshot.enhancedLighting ? 1 : 0)",
            "fog_style = \(snapshot.enhancedLighting ? 1 : 0)",
            "fog_glow = \(snapshot.enhancedLighting ? 1 : 0)",
            "fog_beam = \(snapshot.enhancedLighting ? 1 : 0)",
            "ao = \(snapshot.enhancedLighting ? 1 : 0)",
            "bloom = \(snapshot.enhancedLighting ? 1 : 0)",
            "grading = \(snapshot.enhancedLighting ? 1 : 0)",
            "interpolate = \(snapshot.smootherMotion ? 1 : 0)",
            "fullscreen = \(snapshot.fullscreen ? 1 : 0)",
            "fixed_cam_controls = \(snapshot.modernControls ? 2 : 0)",
            "tps_pad_controls = \(snapshot.modernControls ? 1 : 0)",
            "tps_auto_aim = \(snapshot.modernControls ? 1 : 0)",
            "skip_doors = \(snapshot.enhancedGameplay ? 1 : 0)",
            "skip_intro = \(snapshot.enhancedGameplay ? 1 : 0)",
            "quick_knife = \(snapshot.enhancedGameplay ? 1 : 0)",
            "knife_always = \(snapshot.enhancedGameplay ? 1 : 0)",
            "weapon_shortcuts = \(snapshot.enhancedGameplay ? 1 : 0)",
            "head_blowoff = \(snapshot.enhancedGameplay ? 1 : 0)",
            "auto_stairs = \(snapshot.enhancedGameplay ? 1 : 0)",
            "rifle_stack = \(snapshot.enhancedGameplay ? 1 : 0)",
            "item_models = \(snapshot.enhancedGameplay ? 1 : 0)",
            "battle_unlocked = \(snapshot.enhancedGameplay ? 1 : 0)",
            "difficulty_select = \(snapshot.enhancedGameplay ? 1 : 0)"
        ]
        if let iso = snapshot.isoURL, !snapshot.bundleISO {
            lines.append("iso = \(iso.path)")
        }
        try? (lines.joined(separator: "\n") + "\n").write(to: iniURL, atomically: true, encoding: .utf8)
    }

    private func readProjectVersion(repoRoot: URL) -> String {
        let cmakePath = repoRoot.appendingPathComponent("CMakeLists.txt")
        guard let text = try? String(contentsOf: cmakePath, encoding: .utf8),
              let range = text.range(of: #"project\(recvx_pc VERSION ([0-9.]+)"#, options: .regularExpression) else {
            return "0.8.4"
        }
        let match = String(text[range])
        return match.components(separatedBy: " ").last ?? "0.8.4"
    }

    private func findTool(_ name: String, pathEnv: String) -> String? {
        for dir in pathEnv.split(separator: ":") {
            let path = "\(dir)/\(name)"
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    private func runShell(_ command: String, repoRoot: URL, pathEnv: String) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
                proc.arguments = ["-c", command]
                proc.currentDirectoryURL = repoRoot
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

                Task { @MainActor in
                    self.currentProcess = proc
                }

                do {
                    try proc.run()
                    proc.waitUntilExit()
                    pipe.fileHandleForReading.readabilityHandler = nil
                    if proc.terminationStatus == 0 {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: BuilderError.message("Command failed with exit code \(proc.terminationStatus)"))
                    }
                } catch {
                    pipe.fileHandleForReading.readabilityHandler = nil
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

private struct BuildSnapshot {
    let repoRoot: URL
    let outputDir: URL
    let appBundleURL: URL
    let isoURL: URL?
    let bundleISO: Bool
    let customCover: URL?
    let resScale: Int
    let antiAliasing: Int
    let metalFX: Bool
    let metalFrameGen: Bool
    let hdrOutput: Bool
    let vrrPacing: Bool
    let enhancedLighting: Bool
    let smootherMotion: Bool
    let fullscreen: Bool
    let modernControls: Bool
    let enhancedGameplay: Bool
    let autoInstallDeps: Bool
    let cleanBuildAfter: Bool
    let pathEnv: String
}

private enum BuilderError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

// MARK: - SwiftUI HIG Interface

struct ContentView: View {
    @StateObject private var model = BuilderModel()

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    ISODropRow(
                        title: "Code: Veronica X",
                        subtitle: "NTSC-U (SLUS-20184) · Optional (or choose on launch)",
                        url: $model.isoURL,
                        disabled: model.isBuilding,
                        onChoose: { model.pickISO() }
                    )
                    if model.isoURL != nil {
                        Toggle(isOn: $model.bundleISO) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Bundle ISO Inside .app")
                                Text("Copies game.iso into the app bundle so you can delete the original ISO afterwards")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .disabled(model.isBuilding)
                    }
                } header: {
                    Text("Game Disc")
                }

                Section {
                    Picker("Internal Resolution", selection: $model.resolution) {
                        ForEach(RecvxResolutionOption.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    Picker("Anti-Aliasing", selection: $model.antiAliasing) {
                        ForEach(RecvxAntiAliasingOption.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    Toggle(isOn: $model.metalFX) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("MetalFX Upscaling")
                            Text("Apple MetalFX spatial upscaling from internal resolution to display")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: $model.metalFrameGen) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Metal Frame Gen & Pacing")
                            Text("Metal-paced presentation with MetalFX Frame Interpolation on macOS 26+")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: $model.hdrOutput) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("HDR Output (EDR)")
                            Text("Expand bright highlights on XDR/HDR displays while keeping UI at paper white")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: $model.vrrPacing) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("VRR / ProMotion Pacing")
                            Text("Cap frame pacing just below display ceiling for ProMotion & VRR monitors")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: $model.enhancedLighting) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enhanced Lighting & Post-Processing")
                            Text("Per-pixel lighting, flashlight + shadows, wet surfaces, enhanced fog, AO, bloom & 16× aniso")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: $model.smootherMotion) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Smoother Motion")
                            Text("Smooth motion between game frames (configurable in-game via F1)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: $model.fullscreen) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Fullscreen & Apple Game Mode")
                            Text("Launch in native fullscreen space (toggle in-game with F11)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Graphics & Display")
                }
                .disabled(model.isBuilding)

                Section {
                    Toggle(isOn: $model.modernControls) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Modern Controller Layout")
                            Text("Off = original tank controls · On = modern camera-relative controls & aim snap")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: $model.enhancedGameplay) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enhanced Gameplay QoL")
                            Text("Door/intro skips, quick knife, weapon shortcuts, item models & unlocks")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Controls & Gameplay")
                }
                .disabled(model.isBuilding)

                Section {
                    LabeledContent("Cover Art") {
                        HStack(spacing: 8) {
                            if let cover = model.customCover {
                                Text(cover.lastPathComponent)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .foregroundStyle(.primary)
                                Button {
                                    model.customCover = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .disabled(model.isBuilding)
                            } else {
                                Text("Default bundled cover")
                                    .foregroundStyle(.secondary)
                            }
                            Button("Choose…") {
                                model.pickCover()
                            }
                            .disabled(model.isBuilding)
                        }
                    }
                    LabeledContent("Save App To") {
                        HStack(spacing: 8) {
                            Text(model.outputDir.path)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(.secondary)
                            Button("Choose…") {
                                model.pickOutputDir()
                            }
                            .disabled(model.isBuilding)
                        }
                    }
                    Toggle(isOn: $model.autoInstallDeps) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Auto-Install Build Tools")
                            Text("Install missing Homebrew packages (cmake, ninja) if needed")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(model.isBuilding)

                    Toggle(isOn: $model.cleanBuildAfter) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Clean Build Cache After Finish")
                            Text("Removes temporary build-mac files for the smallest disk footprint")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(model.isBuilding)
                } header: {
                    Text("Output & Packaging")
                }

                if !model.logText.isEmpty || model.isBuilding {
                    Section {
                        DisclosureGroup("Build Log", isExpanded: $model.showLog) {
                            ScrollViewReader { proxy in
                                ScrollView {
                                    Text(model.logText)
                                        .font(.system(.caption, design: .monospaced))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .textSelection(.enabled)
                                        .id("logBottom")
                                }
                                .frame(height: 150)
                                .onChange(of: model.logText) { _, _ in
                                    proxy.scrollTo("logBottom", anchor: .bottom)
                                }
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            VStack(spacing: 10) {
                if let err = model.errorMessage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                        Text(err)
                            .font(.callout)
                            .foregroundStyle(.red)
                            .lineLimit(2)
                        Spacer()
                    }
                } else if model.builtApp != nil {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(model.statusMessage)
                            .font(.callout.weight(.medium))
                        Spacer()
                        Button("Launch Game") {
                            model.launchGame()
                        }
                        Button("Reveal in Finder") {
                            model.revealApp()
                        }
                    }
                }

                HStack {
                    if model.isBuilding {
                        ProgressView()
                            .controlSize(.small)
                        Text(model.statusMessage)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Cancel", role: .cancel) {
                            model.cancelBuild()
                        }
                    } else {
                        Text("In-game: F1 Settings & Cheats · F11 Fullscreen")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Build Mac App") {
                            model.startBuild()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.bar)
        }
    }
}

struct ISODropRow: View {
    let title: String
    let subtitle: String
    @Binding var url: URL?
    let disabled: Bool
    let onChoose: () -> Void
    @State private var isTargeted = false

    var body: some View {
        LabeledContent {
            HStack(spacing: 8) {
                if let url {
                    Text(url.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.primary)
                    Button {
                        self.url = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(disabled)
                } else {
                    Text("Drop .iso…")
                        .foregroundStyle(.tertiary)
                }
                Button("Choose…", action: onChoose)
                    .disabled(disabled)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isTargeted ? Color.accentColor : Color.clear, lineWidth: 1.5)
        )
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            guard !disabled, let provider = providers.first else { return false }
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                if let data = item as? Data,
                   let dropped = URL(dataRepresentation: data, relativeTo: nil),
                   dropped.pathExtension.lowercased() == "iso" {
                    DispatchQueue.main.async {
                        self.url = dropped
                    }
                }
            }
            return true
        }
    }
}
