// SPDX-License-Identifier: MIT
// znav-finder — Native macOS Global Hotkey HUD for zsh-znav
//
// Registers an OS-wide Carbon hotkey (default: ⌥⌘G, zero Accessibility permissions)
// that pops up a sub-5ms Spotlight-style HUD backed by zsh-znav's formally verified
// directory bijection, resolves any shortcode/subpath/query, and opens Finder there.

import AppKit
import Carbon.HIToolbox
import Foundation

private let kAppVersion = "1.0.0"

// MARK: - Hotkey Parsing

struct HotkeySpec {
    let keyCode: UInt32
    let modifiers: UInt32
    let display: String

    static let defaultSpec = HotkeySpec(
        keyCode: UInt32(kVK_ANSI_G),
        modifiers: UInt32(optionKey | cmdKey),
        display: "⌥⌘G"
    )

    static func parse(_ raw: String) -> HotkeySpec? {
        let parts = raw
            .lowercased()
            .split(whereSeparator: { $0 == "+" || $0 == "-" || $0 == " " })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }

        var mods: UInt32 = 0
        var modSymbols = ""
        var keyToken: String? = nil

        for token in parts {
            switch token {
            case "ctrl", "control", "ctl":
                if (mods & UInt32(controlKey)) == 0 {
                    mods |= UInt32(controlKey)
                }
            case "opt", "option", "alt":
                if (mods & UInt32(optionKey)) == 0 {
                    mods |= UInt32(optionKey)
                }
            case "shift", "shft":
                if (mods & UInt32(shiftKey)) == 0 {
                    mods |= UInt32(shiftKey)
                }
            case "cmd", "command", "super", "meta":
                if (mods & UInt32(cmdKey)) == 0 {
                    mods |= UInt32(cmdKey)
                }
            default:
                if keyToken != nil { return nil }
                keyToken = token
            }
        }

        guard let key = keyToken, let (vk, label) = keyCodeMap[key], mods != 0 else {
            return nil
        }

        if (mods & UInt32(controlKey)) != 0 { modSymbols += "⌃" }
        if (mods & UInt32(optionKey)) != 0 { modSymbols += "⌥" }
        if (mods & UInt32(shiftKey)) != 0 { modSymbols += "⇧" }
        if (mods & UInt32(cmdKey)) != 0 { modSymbols += "⌘" }

        return HotkeySpec(keyCode: vk, modifiers: mods, display: modSymbols + label)
    }

    private static let keyCodeMap: [String: (UInt32, String)] = [
        "a": (UInt32(kVK_ANSI_A), "A"), "b": (UInt32(kVK_ANSI_B), "B"),
        "c": (UInt32(kVK_ANSI_C), "C"), "d": (UInt32(kVK_ANSI_D), "D"),
        "e": (UInt32(kVK_ANSI_E), "E"), "f": (UInt32(kVK_ANSI_F), "F"),
        "g": (UInt32(kVK_ANSI_G), "G"), "h": (UInt32(kVK_ANSI_H), "H"),
        "i": (UInt32(kVK_ANSI_I), "I"), "j": (UInt32(kVK_ANSI_J), "J"),
        "k": (UInt32(kVK_ANSI_K), "K"), "l": (UInt32(kVK_ANSI_L), "L"),
        "m": (UInt32(kVK_ANSI_M), "M"), "n": (UInt32(kVK_ANSI_N), "N"),
        "o": (UInt32(kVK_ANSI_O), "O"), "p": (UInt32(kVK_ANSI_P), "P"),
        "q": (UInt32(kVK_ANSI_Q), "Q"), "r": (UInt32(kVK_ANSI_R), "R"),
        "s": (UInt32(kVK_ANSI_S), "S"), "t": (UInt32(kVK_ANSI_T), "T"),
        "u": (UInt32(kVK_ANSI_U), "U"), "v": (UInt32(kVK_ANSI_V), "V"),
        "w": (UInt32(kVK_ANSI_W), "W"), "x": (UInt32(kVK_ANSI_X), "X"),
        "y": (UInt32(kVK_ANSI_Y), "Y"), "z": (UInt32(kVK_ANSI_Z), "Z"),
        "0": (UInt32(kVK_ANSI_0), "0"), "1": (UInt32(kVK_ANSI_1), "1"),
        "2": (UInt32(kVK_ANSI_2), "2"), "3": (UInt32(kVK_ANSI_3), "3"),
        "4": (UInt32(kVK_ANSI_4), "4"), "5": (UInt32(kVK_ANSI_5), "5"),
        "6": (UInt32(kVK_ANSI_6), "6"), "7": (UInt32(kVK_ANSI_7), "7"),
        "8": (UInt32(kVK_ANSI_8), "8"), "9": (UInt32(kVK_ANSI_9), "9"),
        "space": (UInt32(kVK_Space), "Space"),
        "slash": (UInt32(kVK_ANSI_Slash), "/"), "/": (UInt32(kVK_ANSI_Slash), "/"),
        "period": (UInt32(kVK_ANSI_Period), "."), ".": (UInt32(kVK_ANSI_Period), "."),
        "semicolon": (UInt32(kVK_ANSI_Semicolon), ";"), ";": (UInt32(kVK_ANSI_Semicolon), ";"),
        "f1": (UInt32(kVK_F1), "F1"), "f2": (UInt32(kVK_F2), "F2"),
        "f3": (UInt32(kVK_F3), "F3"), "f4": (UInt32(kVK_F4), "F4"),
        "f5": (UInt32(kVK_F5), "F5"), "f6": (UInt32(kVK_F6), "F6"),
        "f7": (UInt32(kVK_F7), "F7"), "f8": (UInt32(kVK_F8), "F8"),
        "f9": (UInt32(kVK_F9), "F9"), "f10": (UInt32(kVK_F10), "F10"),
        "f11": (UInt32(kVK_F11), "F11"), "f12": (UInt32(kVK_F12), "F12"),
    ]
}

// MARK: - Global Carbon Hotkey Manager (Zero Accessibility Permission Required)

private final class GlobalHotkey {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private let onTrigger: () -> Void
    private static var activeInstance: GlobalHotkey?

    init(spec: HotkeySpec, onTrigger: @escaping () -> Void) {
        self.onTrigger = onTrigger
        GlobalHotkey.activeInstance = self

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, _, _ in
            DispatchQueue.main.async {
                GlobalHotkey.activeInstance?.onTrigger()
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )

        let hotKeyID = EventHotKeyID(signature: OSType(0x5A4E4156), id: 1) // 'ZNAV'
        let status = RegisterEventHotKey(
            spec.keyCode,
            spec.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        if status != noErr {
            fputs("znav-finder: failed to register global hotkey \(spec.display) (OSStatus \(status))\n", stderr)
        }
    }

    deinit {
        if let ref = hotKeyRef { UnregisterEventHotKey(ref) }
        if let handler = eventHandlerRef { RemoveEventHandler(handler) }
    }
}

// MARK: - znav Bijection Engine Bridge

struct ZnavEntry {
    let rank: Int
    let code: String
    let path: String
    let displayPath: String
    let lowerPath: String
    let lowerBase: String
    let isExactDirect: Bool
}

private struct StatSignature: Equatable {
    let dbMtime: Int64
    let dbSize: Int64
    let walMtime: Int64
    let walSize: Int64
    let homeMtime: Int64
}

final class ZnavEngine {
    let pluginPath: String
    let zshPath: String
    let dataDir: String
    let homeDir: String

    private let syncQueue = DispatchQueue(label: "io.github.dstadulis.zsh-znav.finder.sync", qos: .userInitiated)
    private let stateLock = NSLock()
    private var cachedEntries: [ZnavEntry] = []
    private var codeIndex: [String: ZnavEntry] = [:]
    private var lastSignature: StatSignature?
    private var lastHomeMtime: Int64 = 0
    private var isSyncing = false

    init(pluginPath: String, zshPath: String, dataDir: String, homeDir: String) {
        self.pluginPath = pluginPath
        self.zshPath = zshPath
        self.dataDir = dataDir
        self.homeDir = homeDir
    }

    static func resolveZshBinary() -> String {
        let env = ProcessInfo.processInfo.environment
        let fm = FileManager.default
        var isDir: ObjCBool = false
        if let custom = env["ZNAV_ZSH"], !custom.isEmpty,
           fm.isExecutableFile(atPath: custom),
           fm.fileExists(atPath: custom, isDirectory: &isDir), !isDir.boolValue {
            return custom
        }
        for candidate in ["/bin/zsh", "/opt/homebrew/bin/zsh", "/usr/local/bin/zsh"] {
            isDir = false
            if fm.isExecutableFile(atPath: candidate),
               fm.fileExists(atPath: candidate, isDirectory: &isDir), !isDir.boolValue {
                return candidate
            }
        }
        return "/bin/zsh"
    }

    static func resolvePluginPath(explicit: String?, homeDir: String) -> String? {
        let env = ProcessInfo.processInfo.environment
        let fm = FileManager.default
        var candidates: [String] = []
        if let explicit, !explicit.isEmpty { candidates.append(explicit) }
        if let fromEnv = env["ZNAV_PLUGIN_PATH"], !fromEnv.isEmpty { candidates.append(fromEnv) }

        if let exePath = Bundle.main.executablePath ?? CommandLine.arguments.first {
            let exeURL = URL(fileURLWithPath: exePath).resolvingSymlinksInPath()
            let dir = exeURL.deletingLastPathComponent()
            candidates.append(dir.appendingPathComponent("znav.plugin.zsh").path)
            candidates.append(dir.deletingLastPathComponent().appendingPathComponent("znav.plugin.zsh").path)
        }

        let omzCustom = env["ZSH_CUSTOM"] ?? "\(homeDir)/.oh-my-zsh/custom"
        candidates.append("\(omzCustom)/plugins/zsh-znav/zsh-znav.plugin.zsh")
        candidates.append("\(omzCustom)/zsh-znav.zsh")
        candidates.append("\(homeDir)/.local/share/zsh-znav/znav.plugin.zsh")

        for raw in candidates {
            let resolved = URL(fileURLWithPath: raw).resolvingSymlinksInPath().path
            if fm.isReadableFile(atPath: resolved) {
                return resolved
            }
        }
        return nil
    }

    func snapshotEntries() -> ([ZnavEntry], [String: ZnavEntry]) {
        stateLock.lock()
        defer { stateLock.unlock() }
        return (cachedEntries, codeIndex)
    }

    private func fileStat(_ path: String) -> (Int64, Int64) {
        var st = stat()
        if lstat(path, &st) == 0 {
            let mtime = Int64(st.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(st.st_mtimespec.tv_nsec)
            return (mtime, Int64(st.st_size))
        }
        return (0, 0)
    }

    private func currentSignature() -> StatSignature {
        let db = fileStat("\(dataDir)/db.tsv")
        let wal = fileStat("\(dataDir)/wal.log")
        let home = fileStat(homeDir)
        return StatSignature(
            dbMtime: db.0, dbSize: db.1,
            walMtime: wal.0, walSize: wal.1,
            homeMtime: home.0
        )
    }

    private func makeDisplayPath(_ path: String) -> String {
        if path == homeDir { return "~" }
        if path.hasPrefix(homeDir + "/") {
            return "~/" + String(path.dropFirst(homeDir.count + 1))
        }
        return path
    }

    private func runZsh(script: String, args: [String]) -> (Int32, String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: zshPath)
        proc.arguments = ["-fc", script, "--"] + args

        var env = ProcessInfo.processInfo.environment
        env["HOME"] = homeDir
        env["ZNAV_DATA_DIR"] = dataDir
        env["ZNAV_CDABLE_VARS"] = "0"
        env["ZNAV_AUTO_SEED"] = "0"
        if env["LC_ALL"] == nil && env["LANG"] == nil {
            env["LANG"] = "en_US.UTF-8"
        }
        proc.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
        } catch {
            return (-1, "")
        }

        let data = outPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        let output = String(data: data, encoding: .utf8) ?? ""
        return (proc.terminationStatus, output)
    }

    private func parseTSV(_ tsv: String) -> ([ZnavEntry], [String: ZnavEntry]) {
        var entries: [ZnavEntry] = []
        var byCode: [String: ZnavEntry] = [:]
        let fm = FileManager.default
        var isDir: ObjCBool = false

        for line in tsv.split(separator: "\n", omittingEmptySubsequences: true) {
            let cols = line.split(separator: "\t", maxSplits: 5, omittingEmptySubsequences: false)
            guard cols.count == 6 else { continue }
            let rank = Int(cols[0]) ?? (entries.count + 1)
            let code = String(cols[1])
            let path = String(cols[5])
            isDir = false
            guard fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { continue }
            let base = (path as NSString).lastPathComponent
            let entry = ZnavEntry(
                rank: rank,
                code: code,
                path: path,
                displayPath: makeDisplayPath(path),
                lowerPath: path.lowercased(),
                lowerBase: base.lowercased(),
                isExactDirect: false
            )
            entries.append(entry)
            if !code.isEmpty {
                byCode[code] = entry
                byCode[code.lowercased()] = entry
            }
        }
        return (entries, byCode)
    }

    func refreshSync(seedHome: Bool = false) {
        let sig = currentSignature()
        let script = seedHome
            ? "source \"$1\" && znav seed \"$HOME\" >/dev/null 2>&1; znav list --tsv"
            : "source \"$1\" && znav list --tsv"
        let (rc, out) = runZsh(script: script, args: [pluginPath])
        guard rc == 0 else { return }
        let (entries, byCode) = parseTSV(out)
        stateLock.lock()
        cachedEntries = entries
        codeIndex = byCode
        lastSignature = currentSignature()
        lastHomeMtime = sig.homeMtime
        stateLock.unlock()
    }

    func refreshIfNeededAsync(force: Bool = false, seedHome: Bool = false, completion: (() -> Void)? = nil) {
        syncQueue.async { [weak self] in
            guard let self else { return }
            let sig = self.currentSignature()
            self.stateLock.lock()
            let needsRefresh = force || self.cachedEntries.isEmpty || self.lastSignature != sig
            let shouldSeed = seedHome || (self.lastHomeMtime != 0 && sig.homeMtime != self.lastHomeMtime)
            if !needsRefresh || self.isSyncing {
                self.stateLock.unlock()
                if let completion { DispatchQueue.main.async(execute: completion) }
                return
            }
            self.isSyncing = true
            self.stateLock.unlock()

            self.refreshSync(seedHome: shouldSeed)

            self.stateLock.lock()
            self.isSyncing = false
            self.stateLock.unlock()

            if let completion {
                DispatchQueue.main.async(execute: completion)
            }
        }
    }

    private func orderedSubstrings(_ haystack: String, tokens: [String]) -> Bool {
        var searchStart = haystack.startIndex
        for tok in tokens {
            guard !tok.isEmpty else { continue }
            guard let range = haystack.range(of: tok, range: searchStart..<haystack.endIndex) else {
                return false
            }
            searchStart = range.upperBound
        }
        return true
    }

    private func isDirectory(_ path: String) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    }

    private func childSubdirMatches(baseDir: String, codePrefix: String, rest: String, limit: Int) -> [ZnavEntry] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: baseDir) else { return [] }
        let restLow = rest.lowercased()
        let showHidden = rest.hasPrefix(".")

        var exact: [ZnavEntry] = []
        var prefix: [ZnavEntry] = []
        var sub: [ZnavEntry] = []

        for name in names.sorted() {
            if !showHidden && name.hasPrefix(".") { continue }
            let full = (baseDir as NSString).appendingPathComponent(name)
            guard isDirectory(full) else { continue }
            let nl = name.lowercased()
            let codeLabel = codePrefix.isEmpty ? name : "\(codePrefix)/\(name)"
            let entry = ZnavEntry(
                rank: 0,
                code: codeLabel,
                path: full,
                displayPath: makeDisplayPath(full),
                lowerPath: full.lowercased(),
                lowerBase: nl,
                isExactDirect: true
            )
            if restLow.isEmpty || nl == restLow {
                exact.append(entry)
            } else if nl.hasPrefix(restLow) {
                prefix.append(entry)
            } else if nl.contains(restLow) {
                sub.append(entry)
            }
        }
        return Array((exact + prefix + sub).prefix(limit))
    }

    /// Sub-millisecond live match preview mirroring zsh-znav's exact bijection & resolve(Q) priority.
    func liveMatches(for rawQuery: String, limit: Int = 7) -> [ZnavEntry] {
        let (entries, byCode) = snapshotEntries()
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.isEmpty {
            return Array(entries.prefix(limit))
        }

        if trimmed == "~" || trimmed == "~/" {
            let homeEntry = ZnavEntry(
                rank: 0, code: "~", path: homeDir, displayPath: "~",
                lowerPath: homeDir.lowercased(),
                lowerBase: (homeDir as NSString).lastPathComponent.lowercased(),
                isExactDirect: true
            )
            return [homeEntry] + Array(entries.prefix(max(0, limit - 1)))
        }

        // Literal ~/ or / path preview
        if trimmed.hasPrefix("~/") || trimmed.hasPrefix("/") {
            let expanded = trimmed.hasPrefix("~/")
                ? homeDir + "/" + String(trimmed.dropFirst(2))
                : trimmed
            let cleaned = (expanded as NSString).standardizingPath
            if isDirectory(cleaned) {
                var results: [ZnavEntry] = [
                    ZnavEntry(
                        rank: 0, code: "path", path: cleaned,
                        displayPath: makeDisplayPath(cleaned),
                        lowerPath: cleaned.lowercased(),
                        lowerBase: (cleaned as NSString).lastPathComponent.lowercased(),
                        isExactDirect: true
                    )
                ]
                if trimmed.hasSuffix("/") {
                    results.append(contentsOf: childSubdirMatches(baseDir: cleaned, codePrefix: "", rest: "", limit: limit - 1))
                }
                return Array(results.prefix(limit))
            }
            let parent = (expanded as NSString).deletingLastPathComponent
            let partial = (expanded as NSString).lastPathComponent
            if isDirectory(parent) {
                let kids = childSubdirMatches(baseDir: parent, codePrefix: "", rest: partial, limit: limit)
                if !kids.isEmpty { return kids }
            }
        }

        // Shortcode + subpath preview: e.g. `cr/zsh-znav` or `cr/`
        if let slashIdx = trimmed.firstIndex(of: "/"), !trimmed.hasPrefix("/") {
            let head = String(trimmed[..<slashIdx])
            let rest = String(trimmed[trimmed.index(after: slashIdx)...])
            if let baseEntry = byCode[head] ?? byCode[head.lowercased()] {
                if rest.isEmpty {
                    let subKids = childSubdirMatches(baseDir: baseEntry.path, codePrefix: baseEntry.code, rest: "", limit: limit - 1)
                    return [baseEntry] + subKids
                }
                let directSub = (baseEntry.path as NSString).appendingPathComponent(rest)
                if isDirectory(directSub) {
                    return [ZnavEntry(
                        rank: 0,
                        code: "\(baseEntry.code)/\(rest)",
                        path: directSub,
                        displayPath: makeDisplayPath(directSub),
                        lowerPath: directSub.lowercased(),
                        lowerBase: (directSub as NSString).lastPathComponent.lowercased(),
                        isExactDirect: true
                    )]
                }
                if !rest.contains("/") {
                    let subKids = childSubdirMatches(baseDir: baseEntry.path, codePrefix: baseEntry.code, rest: rest, limit: limit)
                    if !subKids.isEmpty { return subKids }
                }
            }
        }

        let hasColon = trimmed.contains(":")
        let tokens: [String]
        if hasColon {
            tokens = trimmed.split(separator: ":").map { String($0).lowercased() }.filter { !$0.isEmpty }
        } else {
            tokens = trimmed.split(whereSeparator: { $0.isWhitespace }).map { String($0).lowercased() }.filter { !$0.isEmpty }
        }
        guard !tokens.isEmpty else { return Array(entries.prefix(limit)) }

        var results: [ZnavEntry] = []
        var seenPaths = Set<String>()

        func appendIfNew(_ entry: ZnavEntry) {
            if results.count < limit && seenPaths.insert(entry.path).inserted {
                results.append(entry)
            }
        }

        if !hasColon && tokens.count == 1 {
            let q = tokens[0]
            // Tier 1: Exact znav shortcode match
            if let exact = byCode[trimmed] ?? byCode[q] {
                appendIfNew(exact)
            }
            // Tier 2: Shortcode prefix match (in znav rank order)
            for e in entries where e.code.lowercased().hasPrefix(q) {
                appendIfNew(e)
            }
            // Tier 3: Primary basename substring match
            for e in entries where e.lowerBase.contains(q) {
                appendIfNew(e)
            }
            // Tier 4: Path substring match
            for e in entries where e.lowerPath.contains(q) {
                appendIfNew(e)
            }
            return results
        }

        // Multi-token: first check shortcode + relative subpath (`cr zsh-znav`)
        if !hasColon && tokens.count >= 2, let baseEntry = byCode[tokens[0]] {
            let rel = trimmed.split(whereSeparator: { $0.isWhitespace }).dropFirst().joined(separator: "/")
            let joined = (baseEntry.path as NSString).appendingPathComponent(rel)
            if isDirectory(joined) {
                appendIfNew(ZnavEntry(
                    rank: 0,
                    code: "\(baseEntry.code)/\(rel)",
                    path: joined,
                    displayPath: makeDisplayPath(joined),
                    lowerPath: joined.lowercased(),
                    lowerBase: (joined as NSString).lastPathComponent.lowercased(),
                    isExactDirect: true
                ))
            }
        }

        // Multi-token primary: last token in basename + ordered substrings in full path
        if let lastTok = tokens.last {
            for e in entries where e.lowerBase.contains(lastTok) && orderedSubstrings(e.lowerPath, tokens: tokens) {
                appendIfNew(e)
            }
        }
        // Multi-token fallback: ordered substrings anywhere in full path
        for e in entries where orderedSubstrings(e.lowerPath, tokens: tokens) {
            appendIfNew(e)
        }
        return results
    }

    /// Authoritative resolution delegating to `znav open -p` (handles auto-seeding $HOME, subpaths, full K(d) candidates).
    func resolveAuthoritative(_ rawQuery: String) -> String? {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "~" || trimmed == "~/" {
            return homeDir
        }

        // Split whitespace tokens cleanly unless literal path or colon query
        let parts: [String]
        if trimmed.hasPrefix("/") || trimmed.hasPrefix("~/") || trimmed.contains(":") || trimmed.contains("/") {
            parts = [trimmed]
        } else {
            parts = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        }

        let script = "source \"$1\" && shift && znav open -p -- \"$@\""
        let (rc, out) = runZsh(script: script, args: [pluginPath] + parts)
        guard rc == 0 else { return nil }
        let resolved = out.trimmingCharacters(in: CharacterSet.newlines)
        guard !resolved.isEmpty, isDirectory(resolved) else { return nil }
        return resolved
    }

    /// Records a Finder open as a Log-Epoch visit asynchronously (0ms impact on Finder launch).
    func recordVisitAsync(path: String) {
        syncQueue.async { [weak self] in
            guard let self else { return }
            let script = "source \"$1\" && znav open -p --record --no-seed -- \"$2\" >/dev/null"
            _ = self.runZsh(script: script, args: [self.pluginPath, path])
            self.refreshSync(seedHome: false)
        }
    }
}

// MARK: - Finder Opener

private enum FinderLauncher {
    static func open(path: String, newWindow: Bool) {
        let url = URL(fileURLWithPath: path, isDirectory: true)
        if newWindow {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            proc.arguments = [
                "-e", "on run argv",
                "-e", "tell application \"Finder\"",
                "-e", "make new Finder window to POSIX file (item 1 of argv)",
                "-e", "activate",
                "-e", "end tell",
                "-e", "end run",
                "--", path
            ]
            proc.standardOutput = Pipe()
            proc.standardError = Pipe()
            if (try? proc.run()) != nil {
                proc.waitUntilExit()
                if proc.terminationStatus == 0 { return }
            }
        }

        if let finderURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder") {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.open([url], withApplicationAt: finderURL, configuration: cfg) { _, err in
                if err != nil {
                    NSWorkspace.shared.open(url)
                }
            }
        } else {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Spotlight-Style Floating HUD Panel

private final class HudPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class MatchRowView: NSView {
    let codeLabel = NSTextField(labelWithString: "")
    let pathLabel = NSTextField(labelWithString: "")
    let badgeLabel = NSTextField(labelWithString: "")
    var onClick: (() -> Void)?

    var isSelected: Bool = false {
        didSet { updateColors() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 6

        codeLabel.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .semibold)
        codeLabel.lineBreakMode = .byTruncatingTail
        codeLabel.translatesAutoresizingMaskIntoConstraints = false

        pathLabel.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        pathLabel.lineBreakMode = .byTruncatingMiddle
        pathLabel.translatesAutoresizingMaskIntoConstraints = false

        badgeLabel.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        badgeLabel.alignment = .right
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(codeLabel)
        addSubview(pathLabel)
        addSubview(badgeLabel)

        NSLayoutConstraint.activate([
            codeLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            codeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            codeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 72),
            codeLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 140),

            pathLabel.leadingAnchor.constraint(equalTo: codeLabel.trailingAnchor, constant: 8),
            pathLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            pathLabel.trailingAnchor.constraint(lessThanOrEqualTo: badgeLabel.leadingAnchor, constant: -8),

            badgeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            badgeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 24),
        ])
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(entry: ZnavEntry, selected: Bool) {
        codeLabel.stringValue = entry.code == "~" || entry.code == "path" ? entry.code : "~\(entry.code)"
        pathLabel.stringValue = entry.displayPath
        badgeLabel.stringValue = entry.rank > 0 ? "#\(entry.rank)" : "dir"
        isSelected = selected
    }

    private func updateColors() {
        if isSelected {
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.24).cgColor
            codeLabel.textColor = NSColor.controlAccentColor
            pathLabel.textColor = NSColor.labelColor
            badgeLabel.textColor = NSColor.secondaryLabelColor
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            codeLabel.textColor = NSColor.secondaryLabelColor
            pathLabel.textColor = NSColor.labelColor.withAlphaComponent(0.88)
            badgeLabel.textColor = NSColor.tertiaryLabelColor
        }
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
}

private final class HudController: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    private let engine: ZnavEngine
    private let hotkeyDisplay: String
    private let exitOnDismiss: Bool

    private let panel: HudPanel
    private let searchField = NSTextField(string: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let rowsStack = NSStackView()
    private var rowViews: [MatchRowView] = []

    private var currentMatches: [ZnavEntry] = []
    private var selectedIndex: Int = 0
    private var previousApp: NSRunningApplication?

    private let maxRows = 7
    private let panelWidth: CGFloat = 620
    private let rowHeight: CGFloat = 30

    init(engine: ZnavEngine, hotkeyDisplay: String, exitOnDismiss: Bool) {
        self.engine = engine
        self.hotkeyDisplay = hotkeyDisplay
        self.exitOnDismiss = exitOnDismiss

        let rect = NSRect(x: 0, y: 0, width: panelWidth, height: 84)
        panel = HudPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.delegate = self

        let visualEffect = NSVisualEffectView(frame: rect)
        visualEffect.material = .hudWindow
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 12
        visualEffect.layer?.masksToBounds = true
        visualEffect.layer?.borderWidth = 1
        visualEffect.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.45).cgColor
        visualEffect.autoresizingMask = [.width, .height]

        let prefixLabel = NSTextField(labelWithString: "~")
        prefixLabel.font = NSFont.monospacedSystemFont(ofSize: 22, weight: .bold)
        prefixLabel.textColor = NSColor.controlAccentColor
        prefixLabel.translatesAutoresizingMaskIntoConstraints = false

        searchField.isBordered = false
        searchField.drawsBackground = false
        searchField.focusRingType = .none
        searchField.font = NSFont.monospacedSystemFont(ofSize: 20, weight: .medium)
        searchField.textColor = NSColor.labelColor
        searchField.placeholderString = "znav shortcode or path…  (⏎ open · ⌘⏎ new window)"
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false

        let hintBadge = NSTextField(labelWithString: hotkeyDisplay)
        hintBadge.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
        hintBadge.textColor = NSColor.tertiaryLabelColor
        hintBadge.translatesAutoresizingMaskIntoConstraints = false

        let divider = NSBox()
        divider.boxType = .separator
        divider.translatesAutoresizingMaskIntoConstraints = false

        rowsStack.orientation = .vertical
        rowsStack.spacing = 2
        rowsStack.alignment = .leading
        rowsStack.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        statusLabel.textColor = NSColor.secondaryLabelColor
        statusLabel.isHidden = true
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        for idx in 0..<maxRows {
            let row = MatchRowView()
            row.translatesAutoresizingMaskIntoConstraints = false
            row.heightAnchor.constraint(equalToConstant: rowHeight).isActive = true
            row.widthAnchor.constraint(equalToConstant: panelWidth - 20).isActive = true
            row.isHidden = true
            row.onClick = { [weak self] in
                guard let self else { return }
                self.selectedIndex = idx
                self.submit(newWindow: NSEvent.modifierFlags.contains(.command))
            }
            rowViews.append(row)
            rowsStack.addArrangedSubview(row)
        }

        visualEffect.addSubview(prefixLabel)
        visualEffect.addSubview(searchField)
        visualEffect.addSubview(hintBadge)
        visualEffect.addSubview(divider)
        visualEffect.addSubview(rowsStack)
        visualEffect.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            prefixLabel.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 16),
            prefixLabel.topAnchor.constraint(equalTo: visualEffect.topAnchor, constant: 13),

            searchField.leadingAnchor.constraint(equalTo: prefixLabel.trailingAnchor, constant: 8),
            searchField.centerYAnchor.constraint(equalTo: prefixLabel.centerYAnchor),
            searchField.trailingAnchor.constraint(equalTo: hintBadge.leadingAnchor, constant: -8),

            hintBadge.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -14),
            hintBadge.centerYAnchor.constraint(equalTo: prefixLabel.centerYAnchor),

            divider.topAnchor.constraint(equalTo: visualEffect.topAnchor, constant: 52),
            divider.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 10),
            divider.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -10),

            rowsStack.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: 6),
            rowsStack.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 10),
            rowsStack.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -10),

            statusLabel.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: 10),
            statusLabel.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -16),
        ])

        panel.contentView = visualEffect
    }

    func toggle() {
        if panel.isVisible {
            hide(restoreFocus: true)
        } else {
            show()
        }
    }

    func show() {
        previousApp = NSWorkspace.shared.frontmostApplication
        searchField.stringValue = ""
        statusLabel.isHidden = true
        selectedIndex = 0
        updateMatches()
        positionOnActiveScreen()

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(searchField)

        // Check for DB/WAL/$HOME updates asynchronously without blocking popup
        engine.refreshIfNeededAsync { [weak self] in
            guard let self, self.panel.isVisible else { return }
            self.updateMatches()
        }
    }

    func hide(restoreFocus: Bool) {
        panel.orderOut(nil)
        if restoreFocus, let prev = previousApp, prev.bundleIdentifier != Bundle.main.bundleIdentifier {
            prev.activate(options: [])
        }
        if exitOnDismiss {
            NSApp.terminate(nil)
        }
    }

    private func activeScreen() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        for screen in NSScreen.screens where NSMouseInRect(mouse, screen.frame, false) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens[0]
    }

    private func computeHeight() -> CGFloat {
        let count = currentMatches.count
        if count > 0 {
            return 60 + CGFloat(count) * (rowHeight + 2) + 8
        }
        return 88
    }

    private func positionOnActiveScreen() {
        let screen = activeScreen().visibleFrame
        let h = computeHeight()
        let x = screen.origin.x + (screen.width - panelWidth) / 2.0
        let topY = screen.origin.y + screen.height * 0.76
        panel.setFrame(NSRect(x: x, y: topY - h, width: panelWidth, height: h), display: true)
    }

    private func resizeKeepingTopEdge() {
        let newH = computeHeight()
        var frame = panel.frame
        let topY = frame.origin.y + frame.height
        frame.size.height = newH
        frame.origin.y = topY - newH
        panel.setFrame(frame, display: true)
    }

    private func updateMatches() {
        let q = searchField.stringValue
        currentMatches = engine.liveMatches(for: q, limit: maxRows)
        if selectedIndex >= currentMatches.count {
            selectedIndex = max(0, currentMatches.count - 1)
        }

        if currentMatches.isEmpty {
            for row in rowViews { row.isHidden = true }
            statusLabel.stringValue = q.isEmpty
                ? "Indexing zsh-znav directories…"
                : "Press ⏎ to resolve \"\(q)\" via zsh-znav (auto-seeding ~/)…"
            statusLabel.textColor = NSColor.secondaryLabelColor
            statusLabel.isHidden = false
        } else {
            statusLabel.isHidden = true
            for (idx, row) in rowViews.enumerated() {
                if idx < currentMatches.count {
                    row.configure(entry: currentMatches[idx], selected: idx == selectedIndex)
                    row.isHidden = false
                } else {
                    row.isHidden = true
                }
            }
        }
        resizeKeepingTopEdge()
    }

    private func refreshSelectionHighlight() {
        for (idx, row) in rowViews.enumerated() where idx < currentMatches.count {
            row.isSelected = (idx == selectedIndex)
        }
    }

    private func submit(newWindow: Bool) {
        let rawQuery = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)

        // Fast O(1) path: if user picked a visible match (or typed exact shortcode/empty), open immediately!
        if !currentMatches.isEmpty && selectedIndex < currentMatches.count {
            let chosen = currentMatches[selectedIndex]
            if FileManager.default.fileExists(atPath: chosen.path) {
                let targetPath = chosen.path
                hide(restoreFocus: false)
                FinderLauncher.open(path: targetPath, newWindow: newWindow)
                engine.recordVisitAsync(path: targetPath)
                return
            }
        }

        // Authoritative fallback via `znav open -p` (covers fresh ~/ dirs via auto-seed, deep K(d) candidates, etc.)
        if let resolved = engine.resolveAuthoritative(rawQuery) {
            hide(restoreFocus: false)
            FinderLauncher.open(path: resolved, newWindow: newWindow)
            engine.recordVisitAsync(path: resolved)
            return
        }

        statusLabel.stringValue = "No matching directory for \"\(rawQuery)\""
        statusLabel.textColor = NSColor.systemRed
        statusLabel.isHidden = false
        NSSound.beep()
    }

    // MARK: NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        selectedIndex = 0
        updateMatches()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)):
            submit(newWindow: NSEvent.modifierFlags.contains(.command))
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            hide(restoreFocus: true)
            return true
        case #selector(NSResponder.moveDown(_:)):
            if !currentMatches.isEmpty {
                selectedIndex = (selectedIndex + 1) % currentMatches.count
                refreshSelectionHighlight()
            }
            return true
        case #selector(NSResponder.moveUp(_:)):
            if !currentMatches.isEmpty {
                selectedIndex = (selectedIndex - 1 + currentMatches.count) % currentMatches.count
                refreshSelectionHighlight()
            }
            return true
        case #selector(NSResponder.insertTab(_:)):
            if !currentMatches.isEmpty && selectedIndex < currentMatches.count {
                let code = currentMatches[selectedIndex].code
                if code != "path" {
                    searchField.stringValue = code
                    selectedIndex = 0
                    updateMatches()
                }
            }
            return true
        default:
            return false
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if panel.isVisible {
            hide(restoreFocus: false)
        }
    }
}

// MARK: - App Delegate & Status Bar Item

private final class AppDelegate: NSObject, NSApplicationDelegate {
    private let engine: ZnavEngine
    private let hotkeySpec: HotkeySpec
    private let onceMode: Bool

    private var hud: HudController?
    private var hotkey: GlobalHotkey?
    private var statusItem: NSStatusItem?

    init(engine: ZnavEngine, hotkeySpec: HotkeySpec, onceMode: Bool) {
        self.engine = engine
        self.hotkeySpec = hotkeySpec
        self.onceMode = onceMode
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupEditMenu()
        hud = HudController(engine: engine, hotkeyDisplay: hotkeySpec.display, exitOnDismiss: onceMode)
        engine.refreshIfNeededAsync(force: true)

        if onceMode {
            DispatchQueue.main.async { [weak self] in
                self?.hud?.show()
            }
            return
        }

        setupMenuBar()
        hotkey = GlobalHotkey(spec: hotkeySpec) { [weak self] in
            self?.hud?.toggle()
        }
    }

    private func setupEditMenu() {
        let mainMenu = NSMenu()
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)
        NSApp.mainMenu = mainMenu
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let btn = item.button {
            if let img = NSImage(systemSymbolName: "folder.badge.magnifyingglass", accessibilityDescription: "znav Finder") {
                img.isTemplate = true
                btn.image = img
            } else {
                btn.title = "~z"
            }
            btn.toolTip = "znav Finder (\(hotkeySpec.display))"
        }

        let menu = NSMenu()
        let openItem = NSMenuItem(title: "Open Directory… (\(hotkeySpec.display))", action: #selector(openHudAction), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        menu.addItem(.separator())

        let refreshItem = NSMenuItem(title: "Refresh znav Index", action: #selector(refreshAction), keyEquivalent: "")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let seedItem = NSMenuItem(title: "Seed ~/ Directories", action: #selector(seedAction), keyEquivalent: "")
        seedItem.target = self
        menu.addItem(seedItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit znav-finder", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        statusItem = item
    }

    @objc private func openHudAction() { hud?.show() }
    @objc private func refreshAction() { engine.refreshIfNeededAsync(force: true) }
    @objc private func seedAction() { engine.refreshIfNeededAsync(force: true, seedHome: true) }
    @objc private func quitAction() { NSApp.terminate(nil) }
}

// MARK: - CLI Entrypoint

private func printUsage() {
    print("""
    Usage: znav-finder [options]

    Native macOS global-shortcut HUD backed by zsh-znav's directory bijection.

    Options:
      --hotkey <spec>   Global shortcut (default: opt+cmd+g, e.g. opt+space, ctrl+opt+space)
      --plugin <path>   Explicit path to znav.plugin.zsh
      --once            Show HUD once and exit after opening or cancelling
      --resolve <query> Resolve <query> headlessly and print canonical path (for testing/CLI)
      --check-hotkey    Validate --hotkey syntax and print its display glyph
      --version         Print version and exit
      -h, --help        Show this help
    """)
}

let args = Array(CommandLine.arguments.dropFirst())
var hotkeyArg = ProcessInfo.processInfo.environment["ZNAV_FINDER_HOTKEY"] ?? "opt+cmd+g"
var pluginArg: String? = nil
var onceMode = false
var checkHotkeyOnly = false
var resolveQuery: String? = nil

var i = 0
while i < args.count {
    switch args[i] {
    case "--hotkey":
        guard i + 1 < args.count else { fputs("znav-finder: --hotkey requires a value\n", stderr); exit(2) }
        hotkeyArg = args[i + 1]; i += 2
    case "--plugin":
        guard i + 1 < args.count else { fputs("znav-finder: --plugin requires a path\n", stderr); exit(2) }
        pluginArg = args[i + 1]; i += 2
    case "--once":
        onceMode = true; i += 1
    case "--check-hotkey":
        checkHotkeyOnly = true; i += 1
    case "--resolve":
        guard i + 1 < args.count else { fputs("znav-finder: --resolve requires a query\n", stderr); exit(2) }
        resolveQuery = args[i + 1]; i += 2
    case "--version":
        print("znav-finder \(kAppVersion)"); exit(0)
    case "-h", "--help":
        printUsage(); exit(0)
    default:
        fputs("znav-finder: unknown option: \(args[i])\n", stderr)
        printUsage()
        exit(2)
    }
}

guard let hotkeySpec = HotkeySpec.parse(hotkeyArg) else {
    fputs("znav-finder: invalid hotkey spec '\(hotkeyArg)' (examples: opt+cmd+g, opt+space, ctrl+opt+space)\n", stderr)
    exit(2)
}

if checkHotkeyOnly {
    print(hotkeySpec.display)
    exit(0)
}

let env = ProcessInfo.processInfo.environment
let homeDir = env["HOME"] ?? NSHomeDirectory()
let xdgData = env["XDG_DATA_HOME"] ?? "\(homeDir)/.local/share"
let dataDir = env["ZNAV_DATA_DIR"] ?? "\(xdgData)/znav"

guard let pluginPath = ZnavEngine.resolvePluginPath(explicit: pluginArg, homeDir: homeDir) else {
    fputs("znav-finder: could not locate znav.plugin.zsh (pass --plugin <path> or set ZNAV_PLUGIN_PATH)\n", stderr)
    exit(1)
}

let engine = ZnavEngine(
    pluginPath: pluginPath,
    zshPath: ZnavEngine.resolveZshBinary(),
    dataDir: dataDir,
    homeDir: homeDir
)

if let query = resolveQuery {
    engine.refreshSync(seedHome: false)
    let matches = engine.liveMatches(for: query, limit: 1)
    if let top = matches.first,
       !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
       (top.code.lowercased() == query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() || top.isExactDirect),
       FileManager.default.fileExists(atPath: top.path) {
        print(top.path)
        exit(0)
    }
    if let resolved = engine.resolveAuthoritative(query) {
        print(resolved)
        exit(0)
    }
    fputs("znav-finder: no matching directory for: \(query)\n", stderr)
    exit(1)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
private let delegate = AppDelegate(engine: engine, hotkeySpec: hotkeySpec, onceMode: onceMode)
app.delegate = delegate
app.run()
