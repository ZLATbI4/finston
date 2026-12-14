import CloudKit
import FinstonCore
import SwiftUI

private enum CloudSyncError: Error { case unavailable, differentAccount, invalidRecord, changedDuringDownload }

actor CloudKitLedger: LedgerSyncTransport {
    private let container: CKContainer
    private let database: CKDatabase
    private let ownerFile: URL
    private let receiptFiles: ReceiptFileStore
    private let zone = CKRecordZone(zoneName: "ExpenseLedger")
    private var token: CKServerChangeToken?
    private var server: [String: (record: CKRecord, item: CloudItem)] = [:]

    static func configured(ledgerURL: URL, receiptFiles: ReceiptFileStore, isolated: Bool) -> CloudKitLedger? {
        guard !isolated, let id = Bundle.main.object(forInfoDictionaryKey: "ExpensesCloudContainer") as? String,
              id.hasPrefix("iCloud.") else { return nil }
        return CloudKitLedger(containerID: id, ownerFile: ledgerURL.deletingPathExtension().appendingPathExtension("owner"),
                              receiptFiles: receiptFiles)
    }

    private init(containerID: String, ownerFile: URL, receiptFiles: ReceiptFileStore) {
        container = CKContainer(identifier: containerID)
        database = container.privateCloudDatabase
        self.ownerFile = ownerFile
        self.receiptFiles = receiptFiles
    }

    func download(for local: Ledger) async throws -> LedgerDownload {
        guard try await container.accountStatus() == .available else { throw CloudSyncError.unavailable }

        let account = try await container.userRecordID().recordName
        let pairedAccount: String?
        do { pairedAccount = try String(contentsOf: ownerFile, encoding: .utf8) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { pairedAccount = nil }
        guard pairedAccount == nil || pairedAccount == account else { throw CloudSyncError.differentAccount }
        if pairedAccount == nil {
            try FileManager.default.createDirectory(at: ownerFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(account.utf8).write(to: ownerFile, options: .atomic)
        }

        try await pull()
        let download = LedgerDownload(items: server.values.map(\.item))
        var merged = local
        merged.merge(cloudItems: download.items)
        let missing = download.missingReceiptIDs(in: merged, files: receiptFiles)
        if missing.isEmpty { return download }
        return try await stageReceipts(missing, items: download.items)
    }

    func upload(_ ledger: Ledger) async throws {
        try await push(ledger.cloudItems)
    }

    private func pull() async throws {
        do {
            try await readChanges()
        } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone || error.code == .changeTokenExpired {
            token = nil
            server.removeAll()
            if error.code != .changeTokenExpired { _ = try await database.save(zone) }
            try await readChanges()
        }
    }

    private func readChanges() async throws {
        var more = true
        while more {
            try Task.checkCancellation()
            let page = try await database.recordZoneChanges(inZoneWith: zone.zoneID, since: token, desiredKeys: ["payload"], resultsLimit: 100)
            for (id, modified) in page.modificationResultsByID {
                let record = try modified.get().record
                guard ["LedgerItem", "ExpenseReceipt", "ConverterFavorites"].contains(record.recordType) else { continue }
                let item = try decode(record)
                guard item.id == id.recordName else { throw CloudSyncError.invalidRecord }
                server[id.recordName] = (record, item)
            }
            for deletion in page.deletions { server.removeValue(forKey: deletion.recordID.recordName) }
            token = page.changeToken
            more = page.moreComing
        }
    }

    private func stageReceipts(_ missing: [UUID], items: [CloudItem]) async throws -> LedgerDownload {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let staging = ReceiptFileStore(directory: directory)
        let batchSize = 8
        var assets: [UUID: URL] = [:]
        do {
            for start in stride(from: 0, to: missing.count, by: batchSize) {
                try Task.checkCancellation()
                let batch = try missing[start..<min(start + batchSize, missing.count)].map { id in
                    guard let entry = server["receipt-\(id.uuidString)"] else { throw CloudSyncError.invalidRecord }
                    return (id, entry.record.recordID, entry.item)
                }
                let downloaded = try await database.records(for: batch.map { $0.1 }, desiredKeys: ["payload", "image"])
                for (id, recordID, expected) in batch {
                    guard let result = downloaded[recordID] else { throw CloudSyncError.invalidRecord }
                    let record = try result.get()
                    guard try decode(record) == expected else { throw CloudSyncError.changedDuringDownload }
                    guard let asset = record["image"] as? CKAsset, let url = asset.fileURL else { throw CloudSyncError.invalidRecord }
                    try staging.restore(from: url, for: id)
                    assets[id] = staging.url(for: id)
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
        return LedgerDownload(items: items, receiptAssets: assets) {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private func decode(_ record: CKRecord) throws -> CloudItem {
        guard let data = record["payload"] as? Data else { throw CloudSyncError.invalidRecord }
        return try JSONDecoder().decode(CloudItem.self, from: data)
    }

    private func push(_ items: [CloudItem]) async throws {
        let changed = items.filter { server[$0.id]?.item != $0 }
        let grouped = Dictionary(grouping: changed) { item in
            if case .receipt = item { return true }
            return false
        }
        try await push(grouped[false, default: []], batchSize: 150)
        try await push(grouped[true, default: []], batchSize: 8)
    }

    private func push(_ changed: [CloudItem], batchSize: Int) async throws {
        for start in stride(from: 0, to: changed.count, by: batchSize) {
            try Task.checkCancellation()
            let batch = changed[start..<min(start + batchSize, changed.count)]
            let mapped = Dictionary(uniqueKeysWithValues: batch.map { ($0.id, $0) })
            var staged: [URL] = []
            defer { for url in staged { try? FileManager.default.removeItem(at: url) } }
            let records = try batch.map { item in
                let receipt: (id: UUID, live: Bool)?
                if case .receipt(let id, let revision) = item { receipt = (id, revision.value != nil) }
                else { receipt = nil }
                let recordType: String
                switch item {
                case .converterFavorites: recordType = "ConverterFavorites"
                case .receipt: recordType = "ExpenseReceipt"
                default: recordType = "LedgerItem"
                }
                let record = server[item.id]?.record ?? CKRecord(
                    recordType: recordType,
                    recordID: CKRecord.ID(recordName: item.id, zoneID: zone.zoneID)
                )
                record["payload"] = try JSONEncoder().encode(item) as NSData
                if let receipt {
                    if receipt.live {
                        let stagedURL = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("jpg")
                        try FileManager.default.copyItem(at: receiptFiles.url(for: receipt.id), to: stagedURL)
                        staged.append(stagedURL)
                        record["image"] = CKAsset(fileURL: stagedURL)
                    } else {
                        record["image"] = nil
                    }
                }
                return record
            }
            let response = try await database.modifyRecords(saving: records, deleting: [], atomically: false)
            var failed: Error?
            for result in response.saveResults {
                switch result.value {
                case .success(let record):
                    if let item = mapped[result.key.recordName] { server[item.id] = (record, item) }
                case .failure(let error): failed = error
                }
            }
            if let failed { throw failed }
        }
    }
}

@MainActor @Observable
final class CloudSync {
    private(set) var lastSuccess: Date?
    private(set) var pending: Bool
    private(set) var active = false
    private(set) var error: String?
    @ObservationIgnored private let service: (any LedgerSyncTransport)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var generation = 0

    init(service: (any LedgerSyncTransport)?, defaults: UserDefaults = .standard) {
        self.service = service
        self.defaults = defaults
        if service != nil {
            lastSuccess = defaults.object(forKey: "cloud.lastSuccess") as? Date
            pending = defaults.object(forKey: "cloud.pending") as? Bool ?? true
        } else {
            pending = false
        }
    }

    var enabled: Bool { service != nil }

    func markChanged() {
        guard enabled else { return }
        generation += 1
        pending = true
        defaults.set(true, forKey: "cloud.pending")
    }

    func sync(
        readLedger: @Sendable () async -> Ledger,
        applyDownload: @Sendable (LedgerDownload) async throws -> Void
    ) async {
        guard let service, !active else { return }
        active = true
        error = nil
        let attempted = generation
        defer { active = false }
        do {
            do {
                try await LedgerSynchronization.run(using: service, readLedger: readLedger, applyDownload: applyDownload)
            } catch let error where Self.shouldRetry(error) {
                try await LedgerSynchronization.run(using: service, readLedger: readLedger, applyDownload: applyDownload)
            }
            lastSuccess = .now
            defaults.set(lastSuccess, forKey: "cloud.lastSuccess")
            pending = generation != attempted
            defaults.set(pending, forKey: "cloud.pending")
        } catch CloudSyncError.unavailable {
            error = L.text("sync.no.account")
        } catch CloudSyncError.differentAccount {
            error = L.text("sync.different.account")
        } catch {
            if !Task.isCancelled {
                self.error = L.text("sync.error")
            }
        }
    }

    private static func shouldRetry(_ error: Error) -> Bool {
        switch error {
        case let cloudError as CKError: cloudError.code == .serverRecordChanged || cloudError.code == .unknownItem
        case CloudSyncError.changedDuringDownload, is LedgerDownload.MissingReceiptAsset: true
        default: false
        }
    }
}

struct CloudSettings: View {
    let cloud: CloudSync
    let sync: () async -> Void

    var body: some View {
        Form {
            Section {
                if !cloud.enabled {
                    Text("sync.unconfigured")
                } else {
                    if let date = cloud.lastSuccess {
                        LabeledContent("sync.last", value: date.formatted(date: .abbreviated, time: .shortened))
                    }
                    if cloud.active {
                        ProgressView("sync.running")
                    } else if cloud.pending {
                        Text("sync.pending")
                    } else {
                        Text("sync.current")
                    }
                    if let error = cloud.error {
                        Label(error, systemImage: "exclamationmark.circle").ledgerSecondary()
                    }
                    Button("sync.now") { Task { await sync() } }
                        .ledgerAction()
                        .disabled(cloud.active)
                }
            } footer: {
                Text("sync.help")
            }
        }
        .ledgerForm()
        .navigationTitle("sync.title")
    }
}
