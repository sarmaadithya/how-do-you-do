import Foundation

/// Writes a small .xlsx workbook. An .xlsx is a zip of XML files, and this app only needs
/// plain tables, so it does without a library.
struct ExcelFile {
    enum Cell {
        case empty
        case text(String)
        case wrapped(String)
        case number(Double)
        case percent(Double)
        case date(Day)
        case month(Month)
        case header(String)
        case moodHeader(String, Mood)
    }

    struct Sheet {
        let name: String
        let widths: [Double]
        let rows: [[Cell]]
    }

    let sheets: [Sheet]

    func data() -> Data {
        var zip = ZipWriter()
        zip.add("[Content_Types].xml", Self.head + #"<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>"#
            + sheets.indices.map { #"<Override PartName="/xl/worksheets/sheet\#($0 + 1).xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>"# }.joined()
            + "</Types>")
        zip.add("_rels/.rels", Self.head + #"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>"#)
        zip.add("xl/workbook.xml", Self.head + #"<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>"#
            + sheets.enumerated().map { #"<sheet name="\#(Self.escape($1.name))" sheetId="\#($0 + 1)" r:id="rId\#($0 + 1)"/>"# }.joined()
            + "</sheets></workbook>")
        zip.add("xl/_rels/workbook.xml.rels", Self.head + #"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">"#
            + sheets.indices.map { #"<Relationship Id="rId\#($0 + 1)" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet\#($0 + 1).xml"/>"# }.joined()
            + #"<Relationship Id="rId\#(sheets.count + 1)" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>"#)
        zip.add("xl/styles.xml", styles)
        for (index, sheet) in sheets.enumerated() {
            zip.add("xl/worksheets/sheet\(index + 1).xml", xml(for: sheet))
        }
        return zip.finish()
    }

    private static let head = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n"

    /// Cell formats: 0 plain, 1 grey header, 2 date, 3 month, 4 percent, 5 wrapped text,
    /// then one coloured header for each mood.
    private var styles: String {
        let fills = Mood.allCases.map { mood in
            #"<fill><patternFill patternType="solid"><fgColor rgb="FF\#(String(format: "%06X", mood.hex))"/></patternFill></fill>"#
        }.joined()
        let moodFormats = Mood.allCases.indices.map { index in
            #"<xf numFmtId="0" fontId="1" fillId="\#(index + 3)" borderId="0" xfId="0" applyFont="1" applyFill="1" applyAlignment="1"><alignment horizontal="center"/></xf>"#
        }.joined()
        return Self.head
            + #"<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="2"><numFmt numFmtId="164" formatCode="yyyy\-mm\-dd"/><numFmt numFmtId="165" formatCode="mmmm\ yyyy"/></numFmts><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>"#
            + #"<fills count="\#(3 + Mood.allCases.count)"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FFE8E8EC"/></patternFill></fill>"# + fills + "</fills>"
            + #"<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>"#
            + #"<cellXfs count="\#(6 + Mood.allCases.count)"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment vertical="top"/></xf><xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>"#
            + [(164, "left"), (165, "left"), (9, "right")].map { #"<xf numFmtId="\#($0.0)" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment horizontal="\#($0.1)" vertical="top"/></xf>"# }.joined()
            + #"<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>"#
            + moodFormats + "</cellXfs></styleSheet>"
    }

    private func xml(for sheet: Sheet) -> String {
        let columns = sheet.widths.enumerated().map {
            #"<col min="\#($0 + 1)" max="\#($0 + 1)" width="\#($1)" customWidth="1"/>"#
        }.joined()
        let rows = sheet.rows.enumerated().map { index, cells in
            let row = index + 1
            return #"<row r="\#(row)">"# + cells.enumerated().map {
                xml(for: $1, at: Self.column($0) + String(row))
            }.joined() + "</row>"
        }.joined()
        let lastCell = Self.column(max(sheet.widths.count, 1) - 1) + String(max(sheet.rows.count, 1))
        return Self.head
            + #"<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetViews><sheetView workbookViewId="0"><pane xSplit="1" ySplit="1" topLeftCell="B2" activePane="bottomRight" state="frozen"/></sheetView></sheetViews><cols>"#
            + columns + "</cols><sheetData>" + rows
            + #"</sheetData><autoFilter ref="A1:\#(lastCell)"/></worksheet>"#
    }

    private func xml(for cell: Cell, at place: String) -> String {
        func number(_ value: Double, _ style: Int) -> String {
            let text = value == value.rounded() ? String(Int(value)) : String(value)
            return #"<c r="\#(place)" s="\#(style)"><v>\#(text)</v></c>"#
        }
        func text(_ value: String, _ style: Int) -> String {
            #"<c r="\#(place)" s="\#(style)" t="inlineStr"><is><t xml:space="preserve">\#(Self.escape(value))</t></is></c>"#
        }
        switch cell {
        case .empty, .text(""), .wrapped(""): return ""
        case .text(let value): return text(value, 0)
        case .wrapped(let value): return text(value, 5)
        case .number(let value): return number(value, 0)
        case .percent(let value): return number(value, 4)
        case .date(let day): return number(Self.serial(day), 2)
        case .month(let month): return number(Self.serial(month.firstDay), 3)
        case .header(let value): return text(value, 1)
        case .moodHeader(let value, let mood):
            return text(value, 6 + (Mood.allCases.firstIndex(of: mood) ?? 0))
        }
    }

    /// Excel counts days from 30 December 1899.
    private static func serial(_ day: Day) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day))!
        return (date.timeIntervalSince1970 / 86_400).rounded() + 25_569
    }

    private static func column(_ index: Int) -> String {
        var index = index, name = ""
        repeat {
            name = String(UnicodeScalar(UInt8(65 + index % 26))) + name
            index = index / 26 - 1
        } while index >= 0
        return name
    }

    private static func escape(_ text: String) -> String {
        // XML doesn't allow control characters other than tab and line breaks.
        let allowed = text.unicodeScalars.filter {
            ($0.value >= 0x20 || $0 == "\n" || $0 == "\t") && $0.value != 0xFFFE && $0.value != 0xFFFF
        }
        return String(String.UnicodeScalarView(allowed))
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

/// A zip archive without compression.
private struct ZipWriter {
    private var body = Data()
    private var directory = Data()
    private var count: UInt16 = 0

    mutating func add(_ name: String, _ text: String) {
        let name = Data(name.utf8), content = Data(text.utf8)
        let offset = UInt32(body.count)
        var info = Data()
        info.append(20 as UInt16)               // version needed
        info.append(0x0800 as UInt16)           // names are UTF-8
        info.append(0 as UInt16)                // stored, not compressed
        info.append(0 as UInt16)                // time
        info.append(0x0021 as UInt16)           // date: 1 January 1980
        info.append(Self.crc(content))
        info.append(UInt32(content.count))
        info.append(UInt32(content.count))
        info.append(UInt16(name.count))
        info.append(0 as UInt16)                // no extra field

        body.append(0x0403_4B50 as UInt32)
        body.append(info)
        body.append(name)
        body.append(content)

        directory.append(0x0201_4B50 as UInt32)
        directory.append(20 as UInt16)
        directory.append(info)
        directory.append(Data(count: 10))       // comment, disk and attributes
        directory.append(offset)
        directory.append(name)
        count += 1
    }

    func finish() -> Data {
        var file = body
        file.append(directory)
        file.append(0x0605_4B50 as UInt32)
        file.append(0 as UInt32)
        file.append(count)
        file.append(count)
        file.append(UInt32(directory.count))
        file.append(UInt32(body.count))
        file.append(0 as UInt16)
        return file
    }

    private static let table: [UInt32] = (0..<256).map { value in
        (0..<8).reduce(UInt32(value)) { crc, _ in crc & 1 == 1 ? 0xEDB8_8320 ^ (crc >> 1) : crc >> 1 }
    }

    private static func crc(_ data: Data) -> UInt32 {
        ~data.reduce(~0 as UInt32) { table[Int(($0 ^ UInt32($1)) & 0xFF)] ^ ($0 >> 8) }
    }
}

private extension Data {
    mutating func append(_ value: some FixedWidthInteger) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
