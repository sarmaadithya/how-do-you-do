import Foundation

/// Reads one sheet of an .xlsx file as rows of text. It handles files written by this app
/// and the same files after they were saved again by Excel, Numbers or LibreOffice.
struct ExcelReader {
    enum Problem: Error { case notExcel, noSheet }

    /// Each row maps a column number, counted from 0, to its text.
    let rows: [[Int: String]]
    /// Some old Mac workbooks count days from 1904 instead of 1900.
    let countsFrom1904: Bool

    init(data: Data, sheet name: String) throws {
        let zip = try ZipReader(data: data)
        guard let workbook = zip.file("xl/workbook.xml") else { throw Problem.notExcel }
        let book = XMLScan(workbook)
        countsFrom1904 = book.elements("workbookPr").contains { ["1", "true"].contains($0["date1904"]) }
        guard let id = book.elements("sheet").first(where: { $0["name"] == name })?["r:id"],
              let links = zip.file("xl/_rels/workbook.xml.rels"),
              let target = XMLScan(links).elements("Relationship").first(where: { $0["Id"] == id })?["Target"],
              let sheet = zip.file(target.hasPrefix("/") ? String(target.dropFirst()) : "xl/" + target)
        else { throw Problem.noSheet }
        let shared = zip.file("xl/sharedStrings.xml").map { SharedStrings($0).values } ?? []
        rows = SheetScan(sheet, shared: shared).rows
    }
}

/// Collects elements and their attributes.
private final class XMLScan: NSObject, XMLParserDelegate {
    private var found: [(name: String, attributes: [String: String])] = []

    init(_ data: Data) {
        super.init()
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
    }

    func elements(_ name: String) -> [[String: String]] {
        found.filter { $0.name == name }.map(\.attributes)
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        found.append((name.withoutPrefix, attributes))
    }
}

/// The text table that Excel moves all words into when it saves a file.
private final class SharedStrings: NSObject, XMLParserDelegate {
    private(set) var values: [String] = []
    private var text = ""
    private var isInText = false
    private var isInPhonetic = false

    init(_ data: Data) {
        super.init()
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        switch name.withoutPrefix {
        case "si": text = ""
        case "t": isInText = !isInPhonetic
        case "rPh": isInPhonetic = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if isInText { text += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?,
                qualifiedName: String?) {
        switch name.withoutPrefix {
        case "si": values.append(text)
        case "t": isInText = false
        case "rPh": isInPhonetic = false
        default: break
        }
    }
}

private final class SheetScan: NSObject, XMLParserDelegate {
    private(set) var rows: [[Int: String]] = []
    private let shared: [String]
    private var row: [Int: String] = [:]
    private var column = -1
    private var type = ""
    private var text = ""
    private var isInValue = false

    init(_ data: Data, shared: [String]) {
        self.shared = shared
        super.init()
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        switch name.withoutPrefix {
        case "row":
            row = [:]
            column = -1
        case "c":
            column = attributes["r"].flatMap(Self.column) ?? column + 1
            type = attributes["t"] ?? ""
            text = ""
        case "v", "t": isInValue = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if isInValue { text += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?,
                qualifiedName: String?) {
        switch name.withoutPrefix {
        case "v", "t": isInValue = false
        case "c":
            if type == "s" {
                if let index = Int(text), shared.indices.contains(index) { row[column] = shared[index] }
            } else if !text.isEmpty {
                row[column] = text
            }
        case "row": rows.append(row)
        default: break
        }
    }

    /// "C12" is column 2.
    private static func column(_ place: String) -> Int? {
        var number = 0
        for letter in place.unicodeScalars.prefix(while: { ("A"..."Z").contains($0) }).prefix(3) {
            number = number * 26 + Int(letter.value) - 64
        }
        return number > 0 ? number - 1 : nil
    }
}

private extension String {
    /// Some programs write "x:row" where others write "row".
    var withoutPrefix: String { split(separator: ":").last.map(String.init) ?? self }
}

/// Unpacks a zip archive. Every position is checked, because the file can come from anywhere.
private struct ZipReader {
    private let bytes: [UInt8]
    private var entries: [String: (method: Int, packed: Int, size: Int, offset: Int)] = [:]
    private static let largestFile = 60_000_000

    init(data: Data) throws {
        bytes = [UInt8](data)
        // The list of contents is at the end, after at most 64 KB of comment.
        let last = bytes.count - 22
        guard last >= 0,
              let end = (max(0, last - 65_535)...last).reversed().first(where: { number($0, 4) == 0x0605_4B50 }),
              let count = number(end + 10, 2), var place = number(end + 16, 4)
        else { throw ExcelReader.Problem.notExcel }
        for _ in 0..<count {
            guard number(place, 4) == 0x0201_4B50,
                  let method = number(place + 10, 2), let packed = number(place + 20, 4),
                  let size = number(place + 24, 4), let nameLength = number(place + 28, 2),
                  let extra = number(place + 30, 2), let comment = number(place + 32, 2),
                  let offset = number(place + 42, 4), place + 46 + nameLength <= bytes.count
            else { throw ExcelReader.Problem.notExcel }
            let name = String(decoding: bytes[(place + 46)..<(place + 46 + nameLength)], as: UTF8.self)
            entries[name] = (method, packed, size, offset)
            place += 46 + nameLength + extra + comment
        }
    }

    func file(_ name: String) -> Data? {
        guard let entry = entries[name], entry.size <= Self.largestFile,
              number(entry.offset, 4) == 0x0403_4B50,
              let nameLength = number(entry.offset + 26, 2),
              let extra = number(entry.offset + 28, 2) else { return nil }
        let start = entry.offset + 30 + nameLength + extra
        guard start + entry.packed <= bytes.count else { return nil }
        let packed = Data(bytes[start..<(start + entry.packed)])
        switch entry.method {
        case 0: return packed
        case 8:
            guard let content = try? (packed as NSData).decompressed(using: .zlib) as Data,
                  content.count == entry.size else { return nil }
            return content
        default: return nil
        }
    }

    private func number(_ place: Int, _ length: Int) -> Int? {
        guard place >= 0, place + length <= bytes.count else { return nil }
        return (0..<length).reduce(0) { $0 | Int(bytes[place + $1]) << (8 * $1) }
    }
}
