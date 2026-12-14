import FinstonCore
import Foundation
import XCTest

final class LedgerSynchronizationTests: XCTestCase {
    func testNewerCloudEditRestoresAReceiptAndPersistsItBeforeUpload() async throws {
        let fixture = try makeReceiptFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let state = LocalLedger(ledger: fixture.deleted, file: fixture.file, receipts: fixture.receipts)
        let transport = StubTransport(
            fetch: { local in
                XCTAssertNil(local.expenses[fixture.expense.id]?.value)
                var merged = local
                merged.merge(cloudItems: fixture.items)
                let download = LedgerDownload(items: fixture.items, receiptAssets: [fixture.receipt.id: fixture.asset])
                XCTAssertEqual(download.missingReceiptIDs(in: merged, files: fixture.receipts), [fixture.receipt.id])
                return download
            },
            push: { upload in
                XCTAssertEqual(upload.entries, [fixture.expense])
                XCTAssertEqual(try fixture.file.read().receipts(for: fixture.expense.id), [fixture.receipt])
                XCTAssertEqual(try Data(contentsOf: fixture.receipts.url(for: fixture.receipt.id)), fixture.bytes)
                throw UploadFailure.expected
            }
        )

        do {
            try await LedgerSynchronization.run(using: transport, readLedger: { await state.ledger },
                                                applyDownload: { try await state.apply($0) })
            XCTFail("The simulated upload should fail")
        } catch UploadFailure.expected {}

        let reopened = try fixture.file.read()
        XCTAssertEqual(reopened.entries, [fixture.expense])
        XCTAssertEqual(reopened.receipts(for: fixture.expense.id), [fixture.receipt])
        XCTAssertEqual(try Data(contentsOf: fixture.receipts.url(for: fixture.receipt.id)), fixture.bytes)

        try fixture.receipts.remove(fixture.receipt.id)
        let recovery = LedgerDownload(items: fixture.items, receiptAssets: [fixture.receipt.id: fixture.asset])
        let repaired = try fixture.file.apply(recovery, to: reopened, receiptFiles: fixture.receipts)
        XCTAssertNil(repaired.ledger)
        XCTAssertEqual(try Data(contentsOf: fixture.receipts.url(for: fixture.receipt.id)), fixture.bytes)
    }

    func testMissingAssetLeavesTheLatestLocalLedgerAvailableForRetry() throws {
        let fixture = try makeReceiptFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let download = LedgerDownload(items: fixture.items)
        var deleted = fixture.deleted
        let delete = try XCTUnwrap(deleted.expenses[fixture.expense.id])
        let later = delete.timestamp.addingTimeInterval(10)
        deleted.expenses[fixture.expense.id] = Revision(nil, timestamp: later)
        var preview = deleted
        preview.merge(cloudItems: download.items)
        XCTAssertTrue(download.missingReceiptIDs(in: preview, files: fixture.receipts).isEmpty)

        var current = deleted
        var edited = fixture.expense
        edited.note = "Changed while the download was pending"
        current.expenses[edited.id] = Revision(edited, timestamp: later.addingTimeInterval(10))
        try fixture.file.write(current)

        XCTAssertThrowsError(try fixture.file.apply(download, to: current, receiptFiles: fixture.receipts)) { error in
            XCTAssertTrue(error is LedgerDownload.MissingReceiptAsset)
        }
        XCTAssertEqual(try fixture.file.read().entries, [edited])
        XCTAssertFalse(fixture.receipts.contains(fixture.receipt.id))

        let retry = LedgerDownload(items: fixture.items, receiptAssets: [fixture.receipt.id: fixture.asset])
        _ = try fixture.file.apply(retry, to: current, receiptFiles: fixture.receipts)
        XCTAssertEqual(try fixture.file.read().entries, [edited])
        XCTAssertEqual(try fixture.file.read().receipts(for: edited.id), [fixture.receipt])
    }

    private func makeReceiptFixture() throws -> ReceiptFixture {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let file = LedgerFile(url: directory.appending(path: "ledger.json"))
        let receipts = ReceiptFileStore(directory: directory.appending(path: "receipts"))
        var deleted = Ledger()
        let category = try XCTUnwrap(deleted.options(.category).first)
        let expense = Expense(amount: 12, currency: "USD", category: category.id)
        let deletion = Date(timeIntervalSince1970: 1_800_000_000)
        deleted.expenses[expense.id] = Revision(nil, timestamp: deletion)
        try file.write(deleted)

        let change = deletion.addingTimeInterval(1)
        let receipt = ReceiptAttachment(expenseID: expense.id, addedAt: change)
        let items: [CloudItem] = [
            .expense(expense.id, Revision(expense, timestamp: change)),
            .receipt(receipt.id, Revision(receipt, timestamp: change))
        ]
        let bytes = Data([1, 2, 3])
        let asset = directory.appending(path: "downloaded.jpg")
        try bytes.write(to: asset)
        return ReceiptFixture(directory: directory, file: file, receipts: receipts, deleted: deleted, expense: expense,
                              receipt: receipt, items: items, bytes: bytes, asset: asset)
    }

    private struct ReceiptFixture: Sendable {
        let directory: URL
        let file: LedgerFile
        let receipts: ReceiptFileStore
        let deleted: Ledger
        let expense: Expense
        let receipt: ReceiptAttachment
        let items: [CloudItem]
        let bytes: Data
        let asset: URL
    }

    private enum UploadFailure: Error { case expected }

    private struct StubTransport: LedgerSyncTransport {
        let fetch: @Sendable (Ledger) throws -> LedgerDownload
        let push: @Sendable (Ledger) throws -> Void

        func download(for local: Ledger) async throws -> LedgerDownload { try fetch(local) }
        func upload(_ ledger: Ledger) async throws { try push(ledger) }
    }

    private actor LocalLedger {
        private(set) var ledger: Ledger
        let file: LedgerFile
        let receipts: ReceiptFileStore

        init(ledger: Ledger, file: LedgerFile, receipts: ReceiptFileStore) {
            self.ledger = ledger
            self.file = file
            self.receipts = receipts
        }

        func apply(_ download: LedgerDownload) throws {
            let result = try file.apply(download, to: ledger, receiptFiles: receipts)
            if let committed = result.ledger { ledger = committed }
        }
    }
}
