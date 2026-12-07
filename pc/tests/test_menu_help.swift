import Foundation

func missing(table: String, layout: String) -> [String] {
    guard let bodyStart = table.range(of: "const Setting g_settings[]")?.lowerBound,
          let bodyEnd = table[bodyStart...].range(of: "\n};")?.lowerBound else {
        return []
    }
    let body = String(table[bodyStart..<bodyEnd])
    let rowRegex = try! NSRegularExpression(pattern: #"\n\s*\{ SP_"#)
    let labelRegex = try! NSRegularExpression(pattern: #"^[A-Z]+, "([^"]+)""#)

    let bodyNS = body as NSString
    let splits = rowRegex.matches(in: body, range: NSRange(location: 0, length: bodyNS.length))
    var nohelp: [String] = []
    for i in 0..<splits.count {
        let start = splits[i].range.upperBound
        let end = (i + 1 < splits.count) ? splits[i + 1].range.lowerBound : bodyNS.length
        let row = bodyNS.substring(with: NSRange(location: start, length: end - start))
        if let m = labelRegex.firstMatch(in: row, range: NSRange(location: 0, length: (row as NSString).length)),
           let r = Range(m.range(at: 1), in: row) {
            let label = String(row[r])
            if !row.contains(".help") {
                nohelp.append(label)
            }
        }
    }

    guard let rowsStart = layout.range(of: "const MenuRow menu_rows[]")?.lowerBound,
          let rowsEnd = layout[rowsStart...].range(of: "const int menu_rows_n")?.lowerBound else {
        return nohelp
    }
    let rows = String(layout[rowsStart..<rowsEnd])
    let entryRegex = try! NSRegularExpression(pattern: #"\n\s*\{ MC_"#)
    let mlRegex = try! NSRegularExpression(pattern: #"ML_(SET|SHORTCUT|MERGED|RETIRED), "([^"]+)""#)

    let rowsNS = rows as NSString
    let entrySplits = entryRegex.matches(in: rows, range: NSRange(location: 0, length: rowsNS.length))
    var helped = Set<String>()
    var hidden = Set<String>()
    for i in 0..<entrySplits.count {
        let start = entrySplits[i].range.upperBound
        let end = (i + 1 < entrySplits.count) ? entrySplits[i + 1].range.lowerBound : rowsNS.length
        let entry = rowsNS.substring(with: NSRange(location: start, length: end - start))
        if let m = mlRegex.firstMatch(in: entry, range: NSRange(location: 0, length: (entry as NSString).length)),
           let kindRange = Range(m.range(at: 1), in: entry),
           let labelRange = Range(m.range(at: 2), in: entry) {
            let kind = String(entry[kindRange])
            let label = String(entry[labelRange])
            if kind == "MERGED" || kind == "RETIRED" {
                hidden.insert(label)
            }
            if entry.contains(".help") {
                helped.insert(label)
            }
        }
    }

    return nohelp.filter { !helped.contains($0) && !hidden.contains($0) }
}

let pcDir: String
if CommandLine.arguments.count > 1 {
    pcDir = CommandLine.arguments[1]
} else {
    pcDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().path
}

let table = (try? String(contentsOfFile: "\(pcDir)/src/host/settings.c", encoding: .utf8)) ?? ""
let layout = (try? String(contentsOfFile: "\(pcDir)/src/host/menu_layout.c", encoding: .utf8)) ?? ""

let bad = missing(table: table, layout: layout)
let broken = layout.replacingOccurrences(of: "\"Crosshair\",\n      .help =", with: "\"Crosshair\",\n      .nohelp =")
if !missing(table: table, layout: broken).contains("Crosshair") {
    print("menu_help self-test: a row without help passed")
    exit(1)
}
if !bad.isEmpty {
    print("rows of the new menu without help (give them .help in menu_layout.c): \(bad.joined(separator: ", "))")
    exit(1)
}
print("menu_help: every row has help")
