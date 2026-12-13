import Foundation

let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("usage: test_menu_tr.swift <pc dir>\n", stderr)
    exit(2)
}

let pcDir = URL(fileURLWithPath: args[1])
let litPattern = #""((?:[^"\\\n]|\\.)*)""#
let langs = ["fr", "de", "es", "ja", "ru", "tr", "pt-BR", "ar", "ko", "it"]
let keep: Set<String> = [
    "EU", "US", "Claire", "Chris", "Steve", "Wesker", "BioRand", "BIORAND", "FXAA", "SMAA",
    "Esc", "Del", "Enter", "Return", "Backspace", "Ctrl F", "Ctrl+V", "Ctrl\\tV", "button hint",
    "XXXX-XXXX", "OK", "Resident Evil Code: Veronica X", "COPY JOIN ADDRESS: both",
    "Escape", "PgUp\\tPgDn", "Up\\tDown",
    " ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!?'",
    "0123456789.:abcdefghijklmnopqrstuvwxyz-#ABCDEFGHJKLMNPQRSTUVWXYZ"
]
let screens = [
    "glue/ui_rows.c", "glue/setup_glue.c", "glue/pause_glue.c", "glue/text_grid.c",
    "glue/import_menu.c", "glue/lobby_glue.c", "glue/give_list.c", "glue/whatsnew_menu.c",
    "glue/enemymdl_list.c", "glue/menu_glue.c", "glue/cast_list.c"
]
let imports = [
    "src/import/import.c", "src/import/dsc.c", "src/import/uc.c",
    "src/import/ob2.c", "src/import/dc.c", "src/import/lang.c"
]
let callsPattern = #"\b(?:tr|ui_hint|text|text_c|text_m|text_fit|line_at|say|ui_rows_say|pc_ui_text\w*|pc_ui_dialog\w*|nm_text)\("#

func regex(_ pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression {
    try! NSRegularExpression(pattern: pattern, options: options)
}

func matches(_ pattern: String, in text: String, options: NSRegularExpression.Options = []) -> [NSTextCheckingResult] {
    let re = regex(pattern, options: options)
    return re.matches(in: text, range: NSRange(text.startIndex..., in: text))
}

func group(_ m: NSTextCheckingResult, _ idx: Int, in text: String) -> String? {
    let r = m.range(at: idx)
    guard r.location != NSNotFound, let sr = Range(r, in: text) else { return nil }
    return String(text[sr])
}

func findallLit(in text: String) -> [String] {
    matches(litPattern, in: text).compactMap { group($0, 1, in: text) }
}

func sub(_ pattern: String, _ replacement: String, in text: String, options: NSRegularExpression.Options = []) -> String {
    let re = regex(pattern, options: options)
    return re.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: replacement)
}

func joined(_ src: String) -> String {
    var s = sub(#"/\*.*?\*/"#, " ", in: src, options: [.dotMatchesLineSeparators])
    s = sub(#"//.*$"#, "", in: s, options: [.anchorsMatchLines])
    s = sub(#""[ \t]+""#, "", in: s)
    s = sub(#""\s*\n\s*""#, "", in: s)
    return s
}

func layoutTexts(_ lay: String) -> Set<String> {
    var out = Set<String>()
    for m in matches(#"\[MC_\w+\] = \{ MS_\w+, "# + litPattern, in: lay) {
        if let g = group(m, 1, in: lay) { out.insert(g) }
    }
    guard let startR = lay.range(of: "const MenuRow menu_rows[]"),
          let endR = lay.range(of: "const int menu_rows_n") else { return out }
    let rows = String(lay[startR.lowerBound..<endR.lowerBound])
    let splitRe = regex(#"\n\s*\{ MC_"#)
    let nsRows = rows as NSString
    var prev = 0
    var parts: [String] = []
    for m in splitRe.matches(in: rows, range: NSRange(location: 0, length: nsRows.length)) {
        parts.append(nsRows.substring(with: NSRange(location: prev, length: m.range.location - prev)))
        prev = m.range.upperBound
    }
    parts.append(nsRows.substring(from: prev))
    for e in parts.dropFirst() {
        if let m = matches(#"^\w+, "# + litPattern, in: e).first, let g = group(m, 1, in: e) {
            out.insert(g)
        }
        for f in ["label", "help"] {
            if let m = matches(#"\."# + f + #" = "# + litPattern, in: e).first, let g = group(m, 1, in: e) {
                out.insert(g)
            }
        }
        if let m = matches(#"^\w+, (?:"# + litPattern + #"|NULL), ML_(?:VAR|ACTION|INFO), NULL, \w+, "# + litPattern, in: e).first,
           let g = group(m, 2, in: e) {
            out.insert(g)
        }
        for m in matches(#"N\(([^)]*)\)"#, in: e) {
            if let inner = group(m, 1, in: e) {
                out.formUnion(findallLit(in: inner))
            }
        }
    }
    return out
}

func callTexts(_ src: String) -> Set<String> {
    var out = Set<String>()
    let ns = src as NSString
    for m in matches(callsPattern, in: src) {
        var depth = 1
        var i = m.range.upperBound
        while depth > 0 && i < ns.length {
            let ch = ns.character(at: i)
            if ch == 40 { depth += 1 }
            else if ch == 41 { depth -= 1 }
            i += 1
        }
        let slice = ns.substring(with: NSRange(location: m.range.upperBound, length: max(0, i - m.range.upperBound)))
        out.formUnion(findallLit(in: slice))
    }
    return out
}

func arrayTexts(_ src: String, every: Bool = false) -> Set<String> {
    var out = Set<String>()
    for m in matches(#"static const char\* const (\w+)\[\w*\] = \{([^}]*)\}"#, in: src) {
        if let name = group(m, 1, in: src), let body = group(m, 2, in: src) {
            if !matches(#"\btr\(\s*"# + NSRegularExpression.escapedPattern(for: name) + #"\["#, in: src).isEmpty {
                out.formUnion(findallLit(in: body))
            }
        }
    }
    if every {
        for m in matches(#"\(const char\* const\[\]\)\{([^}]*)\}"#, in: src) {
            if let body = group(m, 1, in: src) {
                out.formUnion(findallLit(in: body))
            }
        }
    }
    return out
}

func returnedTexts(_ src: String) -> Set<String> {
    var out = Set<String>()
    for m in matches(#"\breturn\b([^;]*);"#, in: src) {
        if let body = group(m, 1, in: src) {
            out.formUnion(findallLit(in: body))
        }
    }
    return out
}

func importTexts(_ src: String) -> Set<String> {
    var out = Set<String>()
    for m in matches(#"\{ "\w+", "# + litPattern + #", "# + litPattern + #", IMPORT_CAT_\w+,\s*"# + litPattern + #",\s*"# + litPattern, in: src) {
        if let a = group(m, 3, in: src) { out.insert(a) }
        if let b = group(m, 4, in: src) { out.insert(b) }
    }
    for m in matches(#"rvz_open_id\([^;]*?"# + litPattern + #"\)"#, in: src) {
        if let a = group(m, 1, in: src) { out.insert(a) }
    }
    for m in matches(#"\[IMPORT_\w+\] = \{ \d+, "# + litPattern + #" \}|#define MARK "# + litPattern, in: src) {
        if let a = group(m, 1, in: src) ?? group(m, 2, in: src) { out.insert(a) }
    }
    return out
}

func unescape(_ texts: Set<String>) -> Set<String> {
    let hexRe = regex(#"(?:\\x[0-9A-Fa-f]{2})+"#)
    var out = Set<String>()
    for t in texts {
        let ns = t as NSString
        let ms = hexRe.matches(in: t, range: NSRange(location: 0, length: ns.length))
        if ms.isEmpty { out.insert(t); continue }
        var res = ""
        var pos = 0
        for m in ms {
            res += ns.substring(with: NSRange(location: pos, length: m.range.location - pos))
            let hexStr = ns.substring(with: m.range).replacingOccurrences(of: "\\x", with: "")
            var bytes: [UInt8] = []
            var idx = hexStr.startIndex
            while idx < hexStr.endIndex {
                let next = hexStr.index(idx, offsetBy: 2)
                if let b = UInt8(hexStr[idx..<next], radix: 16) { bytes.append(b) }
                idx = next
            }
            res += String(decoding: bytes, as: UTF8.self)
            pos = m.range.upperBound
        }
        res += ns.substring(from: pos)
        out.insert(res)
    }
    return out
}

func parseTable(_ text: String) -> [String: [String]] {
    var rows: [String: [String]] = [:]
    for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
        if line.hasPrefix("{ \"") {
            let p = findallLit(in: String(line))
            if !p.isEmpty {
                rows[p[0]] = Array(p.dropFirst())
            }
        }
    }
    return rows
}

func missing(_ texts: Set<String>, _ rows: [String: [String]]) -> [String] {
    var bad: [String] = []
    let alpha2 = regex("[A-Za-z]{2}")
    for t in texts.sorted() {
        if keep.contains(t) || alpha2.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) == nil || t.contains("\\n") || t.hasPrefix("menu") {
            continue
        }
        if let r = rows[t + " (button hint)"] ?? rows[t] {
            let empty = zip(langs, r).compactMap { $1.isEmpty ? $0 : nil }
            if !empty.isEmpty {
                bad.append("\"\(t)\": empty for \(empty.joined(separator: " "))")
            }
        } else {
            bad.append("\"\(t)\": no row")
        }
    }
    return bad
}

func twice(_ rows: [String: [String]]) -> [String] {
    var bad: [String] = []
    for (en, r) in rows {
        for (i, t) in r.enumerated() where i < langs.count {
            if !t.isEmpty && t != en, let again = rows[t], i < again.count, again[i] != "", again[i] != t {
                bad.append("\"\(en)\" in \(langs[i]) is \"\(t)\", which tr() turns into \"\(again[i])\"")
            }
        }
    }
    return bad
}

func rd(_ rel: String) -> String {
    (try? String(contentsOf: pcDir.appendingPathComponent(rel), encoding: .utf8)) ?? ""
}

var texts = layoutTexts(joined(rd("src/host/menu_layout.c")))
for f in screens {
    let s = joined(rd(f))
    texts.formUnion(callTexts(s))
    texts.formUnion(arrayTexts(s))
    texts.formUnion(returnedTexts(s))
}
for f in imports {
    texts.formUnion(unescape(importTexts(joined(rd(f)))))
}
texts.formUnion(arrayTexts(joined(rd("src/host/settings.c")), every: true))
let rows = parseTable(rd("src/host/tr_table.inc"))
let bad = missing(texts, rows) + twice(rows)

if missing(["A text no table has"], rows).isEmpty {
    print("menu_tr self-test: a missing text passed"); exit(1)
}
if twice(["A": ["B"] + Array(repeating: "", count: 9), "B": ["C"] + Array(repeating: "", count: 9)]).isEmpty {
    print("menu_tr self-test: a translation translated again passed"); exit(1)
}
if arrayTexts("static const char* const zz[] = { \"\", \"Zzz\" }; tr(zz[k]);") != ["", "Zzz"] {
    print("menu_tr self-test: a static array given to tr() was not read"); exit(1)
}
if returnedTexts("const char* f(int k) { return k ? \"Zzz\" : \"Yyy\"; }") != ["Zzz", "Yyy"] {
    print("menu_tr self-test: a returned literal was not read"); exit(1)
}
if importTexts("{ \"x\", \"T\", \"S\", IMPORT_CAT_CHARACTERS,\n \"Help.\",\n \"Needs: %s.\", 0 }; rvz_open_id(p, \"ID\", \"Use it.\"); [IMPORT_X] = { 2, \"why\" }, #define MARK \"mark\"") != ["Help.", "Needs: %s.", "Use it.", "why", "mark"] {
    print("menu_tr self-test: an import source's texts were not read"); exit(1)
}
if unescape(["a \\xC3\\x87b"]) != ["a Çb"] {
    print("menu_tr self-test: a \\x escape was not read as UTF-8"); exit(1)
}
if !bad.isEmpty {
    print("new-menu texts not translated in src/host/tr_table.inc (\(bad.count)):")
    for b in bad { print("  \(b)") }
    exit(1)
}
print("menu_tr: \(texts.count) texts, every one translated")
