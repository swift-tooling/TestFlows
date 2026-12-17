import Foundation
import Testing

/// The files that changed in the git repository around a suite's source
/// root, as paths relative to that root (`../…` outside it): what
/// `--changed` hands to `TestFlowCoverage.select`.
public enum TestFlowChanges {
    public enum Failure: Error, CustomStringConvertible {
        case git(arguments: [String], status: Int32, output: String)

        public var description: String {
            switch self {
            case .git(let arguments, let status, let output):
                "git \(arguments.joined(separator: " ")) exited \(status): \(output.trimmingCharacters(in: .whitespacesAndNewlines))"
            }
        }
    }

    public struct Listing: Sendable, Hashable {
        /// What was compared with: the ref as given, or the merge base.
        public let base: String
        public let paths: [String]
    }

    /// Changed since `ref` (`""`: the merge base with the upstream, else
    /// `HEAD`): committed since, staged, unstaged and untracked.
    public static func list(
        root: URL,
        ref: String
    ) throws -> Listing {
        let root = root.resolvingSymlinksInPath().standardizedFileURL
        let top = URL(fileURLWithPath: try git(["rev-parse", "--show-toplevel"], in: root).trimmingCharacters(in: .whitespacesAndNewlines))
            .resolvingSymlinksInPath().standardizedFileURL

        let base: String
        if ref.isEmpty {
            let mergeBase = try? git(["merge-base", "HEAD", "@{upstream}"], in: root).trimmingCharacters(in: .whitespacesAndNewlines)
            base = mergeBase.flatMap { $0.isEmpty ? nil : $0 } ?? "HEAD"
        } else {
            base = ref
        }

        let changed = try git(["diff", "--name-only", base], in: top)
        let untracked = try git(["ls-files", "--others", "--exclude-standard"], in: top)
        let fromTop = (changed + "\n" + untracked)
            .split(separator: "\n")
            .map(String.init)
            .filter { !$0.isEmpty }

        return Listing(
            base: base,
            paths: Array(Set(fromTop.map { relative($0, top: top, root: root) })).sorted()
        )
    }

    /// `path` (relative to the repository's top) relative to `root`.
    @_spi(Testing) public static func relative(
        _ path: String,
        top: URL,
        root: URL
    ) -> String {
        let topParts = top.pathComponents
        let rootParts = root.pathComponents
        let rootFromTop = Array(rootParts.dropFirst(topParts.count))
        let parts = path.split(separator: "/").map(String.init)
        var common = 0
        while common < rootFromTop.count, common < parts.count, rootFromTop[common] == parts[common] {
            common += 1
        }
        let up = Array(repeating: "..", count: rootFromTop.count - common)
        return (up + parts.dropFirst(common)).joined(separator: "/")
    }

    static func git(
        _ arguments: [String],
        in directory: URL
    ) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", directory.path] + arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            throw Failure.git(arguments: arguments, status: process.terminationStatus, output: text)
        }
        return text
    }
}

public extension TestFlowCLI {
    /// The tags `--changed` asks for, said on the way: `nil` runs every
    /// flow, an empty set none. Any failure to read git runs every flow.
    static func changedTags<Registry: TestFlowRegistry>(
        suite: Registry.Type,
        ref: String,
        say: (String) -> Void
    ) -> Set<String>? {
        guard !suite.coverage.isEmpty else {
            say("\(suite.title) declares no coverage: running every flow.")
            return nil
        }
        let root = suite.sourceRoot.map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? URL(fileURLWithPath: ".", isDirectory: true).absoluteURL
        let listing: TestFlowChanges.Listing
        do {
            listing = try TestFlowChanges.list(root: root, ref: ref)
        } catch {
            say("Changed files unknown (\(error)): running every flow.")
            return nil
        }
        let base = listing.base.count == 40 ? String(listing.base.prefix(10)) : listing.base
        switch TestFlowCoverage.select(changed: listing.paths, rules: suite.coverage) {
        case .nothing:
            say("Nothing changed since \(base) that the flows cover: none to run.")
            return []
        case .everything(let path):
            say("Changed since \(base): \(path) runs every flow.")
            return nil
        case .tags(let tags, let reasons):
            say("Changed since \(base): \(listing.paths.count) file\(listing.paths.count == 1 ? "" : "s"), flows tagged \(tags.sorted().joined(separator: ", ")).")
            for reason in reasons.prefix(8) {
                say("  \(reason.path) → \(reason.tags.joined(separator: ", "))")
            }
            if reasons.count > 8 {
                say("  … and \(reasons.count - 8) more")
            }
            return tags
        }
    }
}
