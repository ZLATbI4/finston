import Foundation

private class SpreadsheetXML: NSObject, XMLParserDelegate {
    func parse(_ data: Data) throws {
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = self
        guard parser.parse() else { throw XLSXError.invalidWorkbook }
    }

    func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName name: String, value: String?) {
        parser.abortParsing()
    }

    func parser(_ parser: XMLParser, foundExternalEntityDeclarationWithName name: String, publicID: String?, systemID: String?) {
        parser.abortParsing()
    }

    func tag(_ qualified: String) -> Substring { qualified.split(separator: ":").last ?? "" }
}

struct Spreadsheet {
    struct Row {
        let number: Int
        let values: [Int: String]
    }

    private let archive: XLSXArchive
    private let sheet: String
    let uses1904: Bool

    init(_ data: Data) throws {
        let archive = try XLSXArchive(bytes: data)
        guard let workbookData = try archive.read("xl/workbook.xml"),
              let relationshipData = try archive.read("xl/_rels/workbook.xml.rels") else {
            throw XLSXError.invalidWorkbook
        }
        let workbook = WorkbookXML()
        let relationships = RelationshipXML()
        try workbook.parse(workbookData)
        try relationships.parse(relationshipData)
        guard let id = workbook.firstSheet, let path = relationships.worksheets[id] else {
            throw XLSXError.invalidWorkbook
        }
        self.archive = archive
        self.sheet = path.hasPrefix("/") ? String(path.dropFirst()) : "xl/" + path
        self.uses1904 = workbook.uses1904
    }

    func rows() throws -> [Row] {
        guard let data = try archive.read(sheet) else { throw XLSXError.invalidWorkbook }
        let strings = SharedStringsXML()
        if let sharedStrings = try archive.read("xl/sharedStrings.xml") { try strings.parse(sharedStrings) }
        let parser = SheetXML(strings: strings.values)
        try parser.parse(data)
        return parser.rows
    }
}

private final class WorkbookXML: SpreadsheetXML {
    var firstSheet: String?
    var uses1904 = false

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        switch tag(name) {
        case "sheet":
            if firstSheet == nil { firstSheet = attributes["r:id"] ?? attributes.first { $0.key.hasSuffix(":id") }?.value }
        case "workbookPr":
            uses1904 = ["1", "true"].contains(attributes["date1904"] ?? "")
        default:
            break
        }
    }
}

private final class RelationshipXML: SpreadsheetXML {
    var worksheets: [String: String] = [:]

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        guard tag(name) == "Relationship", attributes["TargetMode"] != "External",
              attributes["Type"]?.hasSuffix("/worksheet") == true,
              let id = attributes["Id"], let target = attributes["Target"]
        else { return }
        worksheets[id] = target
    }
}

private final class SharedStringsXML: SpreadsheetXML {
    var values: [String] = []
    private var text = ""
    private var inText = false
    private var inPhonetic = false

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        switch tag(name) {
        case "si": text = ""
        case "rPh": inPhonetic = true
        case "t": inText = !inPhonetic
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inText { text += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        switch tag(name) {
        case "si": values.append(text)
        case "rPh": inPhonetic = false
        case "t": inText = false
        default: break
        }
    }
}

private final class SheetXML: SpreadsheetXML {
    private let strings: [String]
    private var row: [Int: String] = [:]
    private var rowNumber = 0
    private var column = 0
    private var columnNumber = 0
    private var type = ""
    private var text = ""
    private var inText = false
    var rows: [Spreadsheet.Row] = []

    init(strings: [String]) { self.strings = strings }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        switch tag(name) {
        case "row":
            row = [:]
            rowNumber = attributes["r"].flatMap(Int.init) ?? (rowNumber + 1)
            columnNumber = 0
        case "c":
            let letters = attributes["r"]?.utf8.prefix { (65...90).contains($0) } ?? "".utf8[...]
            if letters.count > 3 { parser.abortParsing(); return }
            column = letters.isEmpty ? columnNumber + 1 : letters.reduce(0) { $0 * 26 + Int($1) - 64 }
            columnNumber = column
            type = attributes["t"] ?? ""
            text = ""
        case "v", "t": inText = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inText { text += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        switch tag(name) {
        case "v", "t": inText = false
        case "c":
            if type == "s", let index = Int(text), strings.indices.contains(index) {
                row[column] = strings[index]
            } else if !text.isEmpty && type != "e" {
                row[column] = text
            }
        case "row":
            if rows.count >= 100_000 { parser.abortParsing(); return }
            rows.append(Spreadsheet.Row(number: rowNumber, values: row))
        default: break
        }
    }
}
