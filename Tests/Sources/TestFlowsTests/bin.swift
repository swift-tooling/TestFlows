import Foundation
@_spi(Testing) import TestFlows

@main
enum TestFlowsTestMain {
    static func main() async {
        await TestFlowCLI.run(
            suite: TestFlowsSuite.self
        )
    }
}

enum TestFlowsSuite: TestFlowRegistry {
    static let title = "TestFlows"

    static let rules: [TestFlowCoverage] = [
        .init(["Sources/Artifacts/"], tags: ["artifacts"]),
        .init(["Sources/Public/"], tags: ["public", "artifacts"]),
        .init(["../Domains/"], tags: ["contracts"]),
        .everything(["Package.swift", "Sources/Routes/"]),
    ]

    static let flows: [TestFlow] = [
        TestFlow(
            "coverage.select",
            title: "Changed paths pick their tags; uncovered paths and everything-rules run every flow; outside the root only where named",
            tags: ["coverage"]
        ) {
            try Expect.equal(TestFlowCoverage.select(changed: [], rules: rules), .nothing, "nothing changed")
            try Expect.equal(
                TestFlowCoverage.select(changed: ["Sources/Artifacts/site/a.swift", "Sources/Public/b.swift"], rules: rules),
                .tags(["artifacts", "public"], reasons: [
                    .init(path: "Sources/Artifacts/site/a.swift", tags: ["artifacts"]),
                    .init(path: "Sources/Public/b.swift", tags: ["artifacts", "public"]),
                ]),
                "tags from every matching rule"
            )
            try Expect.equal(TestFlowCoverage.select(changed: ["Sources/Artifacts/a.swift", "README.md"], rules: rules), .everything(because: "README.md"), "an uncovered path runs everything")
            try Expect.equal(TestFlowCoverage.select(changed: ["Package.swift"], rules: rules), .everything(because: "Package.swift"), "an exact file")
            try Expect.equal(TestFlowCoverage.select(changed: ["Sources/Routes/x.swift"], rules: rules), .everything(because: "Sources/Routes/x.swift"), "an everything-rule")
            try Expect.equal(TestFlowCoverage.select(changed: ["../api/y.swift"], rules: rules), .nothing, "outside the root, not named: ignored")
            try Expect.equal(
                TestFlowCoverage.select(changed: ["../Domains/z.swift"], rules: rules),
                .tags(["contracts"], reasons: [.init(path: "../Domains/z.swift", tags: ["contracts"])]),
                "outside the root, named"
            )
            try Expect.equal(TestFlowCoverage.select(changed: ["Sources/ArtifactsOld/a.swift"], rules: rules), .everything(because: "Sources/ArtifactsOld/a.swift"), "a prefix is a folder, not a name start")
            try Expect.equal(TestFlowCoverage.select(changed: ["x"], rules: []), .everything(because: "the suite declares no coverage"), "no rules, fail safe")
            return []
        },
        TestFlow(
            "changes.relative",
            title: "Repository paths become root-relative, with ../ outside the root",
            tags: ["changes"]
        ) {
            let top = URL(fileURLWithPath: "/repo", isDirectory: true)
            let root = URL(fileURLWithPath: "/repo/src/lib/Sites", isDirectory: true)
            try Expect.equal(TestFlowChanges.relative("src/lib/Sites/Sources/A.swift", top: top, root: root), "Sources/A.swift", "inside")
            try Expect.equal(TestFlowChanges.relative("src/lib/Domains/B.swift", top: top, root: root), "../Domains/B.swift", "a sibling")
            try Expect.equal(TestFlowChanges.relative("runtime/pm2.sh", top: top, root: root), "../../../runtime/pm2.sh", "far outside")
            try Expect.equal(TestFlowChanges.relative("README.md", top: top, root: top), "README.md", "root at the top")
            return []
        },
        TestFlow(
            "arguments.changed",
            title: "--changed, --changed=<ref> and TESTFLOWS_CHANGED",
            tags: ["arguments"]
        ) {
            try Expect.equal(TestFlowArguments.parse(["--changed"], environment: [:]).changed, "", "bare: the merge base")
            try Expect.equal(TestFlowArguments.parse(["--changed=origin/master"], environment: [:]).changed, "origin/master", "a ref")
            let named = TestFlowArguments.parse(["--changed", "artifacts.tree"], environment: [:])
            try Expect.equal(named.changed, "", "a flow name after it")
            try Expect.equal(named.names, ["artifacts.tree"], "stays a flow name")
            try Expect.equal(TestFlowArguments.parse([], environment: ["TESTFLOWS_CHANGED": "1"]).changed, "", "the environment, default")
            try Expect.equal(TestFlowArguments.parse([], environment: ["TESTFLOWS_CHANGED": "HEAD~2"]).changed, "HEAD~2", "the environment, a ref")
            try Expect.equal(TestFlowArguments.parse([], environment: ["TESTFLOWS_CHANGED": "0"]).changed, nil, "the environment, off")
            try Expect.equal(TestFlowArguments.parse([], environment: [:]).changed, nil, "off by default")
            return []
        },
        TestFlow(
            "changes.git",
            title: "This repository's own changes list without failing, relative to the package",
            tags: ["changes", "git"]
        ) {
            let root = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent() // TestFlowsTests
                .deletingLastPathComponent() // Sources
                .deletingLastPathComponent() // Tests
                .deletingLastPathComponent() // TestFlows
            let listing = try TestFlowChanges.list(root: root, ref: "HEAD")
            try Expect.false(listing.paths.contains { $0.hasPrefix("/") }, "relative paths")
            try Expect.equal(listing.base, "HEAD", "the ref as given")
            return [.field("changed", "\(listing.paths.count)")]
        },
    ]
}
