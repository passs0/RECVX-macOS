import Foundation

let args = CommandLine.arguments
guard args.count >= 3 else {
    fputs("usage: test_licenses.swift REPO_ROOT LICENSES_DIR\n", stderr)
    exit(2)
}

let root = URL(fileURLWithPath: args[1])
let licDir = URL(fileURLWithPath: args[2])
let fm = FileManager.default

func read(_ url: URL) -> String {
    (try? String(contentsOf: url, encoding: .utf8)) ?? ""
}

let pattern = try NSRegularExpression(pattern: #"FetchContent_Declare\((\w+)"#)
var deps = Set<String>()
for rel in ["pc/CMakeLists.txt", "pc/server/CMakeLists.txt"] {
    let text = read(root.appendingPathComponent(rel))
    let range = NSRange(text.startIndex..., in: text)
    for m in pattern.matches(in: text, range: range) {
        if let r = Range(m.range(at: 1), in: text) {
            deps.insert(String(text[r]))
        }
    }
}

func txtNames(in dir: URL) -> Set<String> {
    guard let items = try? fm.contentsOfDirectory(atPath: dir.path) else { return [] }
    return Set(items.filter { $0.hasSuffix(".txt") }.map { String($0.dropLast(4)) })
}

let built = txtNames(in: licDir)
let kept = txtNames(in: root.appendingPathComponent("pc/licenses"))
let notices = read(root.appendingPathComponent("THIRD_PARTY_NOTICES.md"))

var fails: [String] = []
for d in deps.subtracting(built).sorted() {
    fails.append("\(d): fetched, but no \(licDir.path)/\(d).txt (add its licence file to RECVX_LICENSES in pc/CMakeLists.txt)")
}
for n in built.union(kept).sorted() {
    if !notices.contains("`\(n).txt`") {
        fails.append("licenses/\(n).txt: not listed in THIRD_PARTY_NOTICES.md")
    }
}

for f in fails {
    print("FAIL \(f)")
}
print("\(deps.count) fetched dependencies, \(built.count) licence texts in the build, \(kept.count) in pc/licenses: \(fails.isEmpty ? "ok" : "FAIL")")
exit(fails.isEmpty ? 0 : 1)
