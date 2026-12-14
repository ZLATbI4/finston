import CZlib
import Foundation

/// A single worksheet of original transactions from the selected report.
public enum ReportXLSX {
    public static func build(_ report: ExpenseReport, name: (UUID?) -> String) throws -> Data {
        guard report.rows.count < 100_000 else { throw XLSXError.unsupportedArchive }
        let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let relation = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        func relationships(_ type: String, _ target: String) -> String {
            """
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
            <Relationship Id="rId1" Type="\(relation)/\(type)" Target="\(target)"/>
            </Relationships>
            """
        }
        var archive = StoredZIP()
        archive.add("[Content_Types].xml", """
            <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
            <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
            <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
            <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
            </Types>
            """)
        archive.add("_rels/.rels", relationships("officeDocument", "xl/workbook.xml"))
        archive.add("xl/workbook.xml", """
            <workbook xmlns="\(main)" xmlns:r="\(relation)">
            <sheets><sheet name="Finston" sheetId="1" r:id="rId1"/></sheets>
            </workbook>
            """)
        archive.add("xl/_rels/workbook.xml.rels", relationships("worksheet", "worksheets/sheet1.xml"))

        let columns = ["date", "operation_type", "original_amount", "original_currency", "category",
                       "subcategory", "payment_method", "account", "note", "operation_id"]
        var sheet = """
            <worksheet xmlns="\(main)"><cols>
            <col min="1" max="1" width="26" customWidth="1"/>
            <col min="2" max="8" width="21" customWidth="1"/>
            <col min="9" max="10" width="40" customWidth="1"/>
            </cols><sheetData>
            """
        func appendRow(_ values: [String], number: Int) throws {
            sheet += "<row r=\"\(number)\">"
            for (index, value) in values.enumerated() {
                let reference = "\(UnicodeScalar(65 + index)!)\(number)"
                if number > 1 && columns[index] == "original_amount" {
                    sheet += "<c r=\"\(reference)\"><v>\(value)</v></c>"
                } else {
                    // Inline strings keep even formula-like notes literal.
                    guard value.utf16.count <= 32_767,
                          value.range(of: #"[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]"#, options: .regularExpression) == nil
                    else { throw XLSXError.unsupportedArchive }
                    let literal = value.replacingOccurrences(of: "&", with: "&amp;")
                        .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
                        .replacingOccurrences(of: "\r", with: "&#13;")
                    sheet += "<c r=\"\(reference)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(literal)</t></is></c>"
                }
            }
            sheet += "</row>"
        }
        try appendRow(columns, number: 1)
        let formatter = ISO8601DateFormatter()
        for (index, row) in report.rows.enumerated() {
            let item = row.expense
            try appendRow([formatter.string(from: item.date), item.operationType.rawValue,
                           NSDecimalNumber(decimal: item.amount).stringValue, item.currency, name(item.category),
                           item.subcategory.map { name($0) } ?? "", item.payment.map { name($0) } ?? "",
                           item.account ?? "", item.note, item.id.uuidString], number: index + 2)
            guard sheet.utf8.count <= 32 * 1024 * 1024 - 64 else { throw XLSXError.unsupportedArchive }
        }
        archive.add("xl/worksheets/sheet1.xml", sheet + "</sheetData></worksheet>")
        return archive.finish()
    }
}

/// ZIP method 0 for the five bounded, ASCII-named Open XML parts.
private struct StoredZIP {
    private var bytes = Data()
    private var directory = Data()
    private var count: UInt16 = 0

    mutating func add(_ path: String, _ xml: String) {
        let content = Data(xml.utf8)
        let checksum = content.withUnsafeBytes { crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, UInt32(content.count)) }
        let offset = UInt32(bytes.count)
        var header = Data()
        // Version, flags, storage method, DOS time and date (1980-01-01).
        for field: UInt16 in [20, 0, 0, 0, 33] { header.appendLE(field) }
        header.appendLE(UInt32(checksum))
        header.appendLE(UInt32(content.count))
        header.appendLE(UInt32(content.count))
        header.appendLE(UInt16(path.utf8.count))
        header.appendLE(UInt16(0))

        bytes.appendLE(UInt32(0x04034b50))
        bytes.append(header)
        bytes.append(contentsOf: path.utf8)
        bytes.append(content)

        directory.appendLE(UInt32(0x02014b50))
        directory.appendLE(UInt16(20))
        directory.append(header)
        directory.append(Data(repeating: 0, count: 10))
        directory.appendLE(offset)
        directory.append(contentsOf: path.utf8)
        count += 1
    }

    mutating func finish() -> Data {
        let offset = UInt32(bytes.count)
        bytes.append(directory)
        bytes.appendLE(UInt32(0x06054b50))
        bytes.appendLE(UInt32(0))
        bytes.appendLE(count)
        bytes.appendLE(count)
        bytes.appendLE(UInt32(directory.count))
        bytes.appendLE(offset)
        bytes.appendLE(UInt16(0))
        return bytes
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
