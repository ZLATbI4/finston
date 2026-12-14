import Foundation

public struct LedgerDownload: Sendable {
    /// The locally committed revisions now require an asset that the download did not stage.
    public struct MissingReceiptAsset: Error {}

    public let items: [CloudItem]
    public let receiptAssets: [UUID: URL]
    private let cleanup: @Sendable () -> Void

    public init(items: [CloudItem], receiptAssets: [UUID: URL] = [:], cleanup: @escaping @Sendable () -> Void = {}) {
        self.items = items
        self.receiptAssets = receiptAssets
        self.cleanup = cleanup
    }

    public func missingReceiptIDs(in merged: Ledger, files: ReceiptFileStore) -> [UUID] {
        items.compactMap { item in
            guard case .receipt(let id, let revision) = item, revision.value != nil,
                  merged.receiptRevisions?[id] == revision, !files.contains(id) else { return nil }
            return id
        }
    }

    fileprivate func releaseAssets() { cleanup() }
}

public protocol LedgerSyncTransport: Sendable {
    func download(for local: Ledger) async throws -> LedgerDownload
    func upload(_ ledger: Ledger) async throws
}

public enum LedgerSynchronization {
    public static func run(
        using transport: any LedgerSyncTransport,
        readLedger: @Sendable () async -> Ledger,
        applyDownload: @Sendable (LedgerDownload) async throws -> Void
    ) async throws {
        let download = try await transport.download(for: readLedger())
        defer { download.releaseAssets() }
        try Task.checkCancellation()
        try await applyDownload(download)
        try Task.checkCancellation()
        try await transport.upload(readLedger())
    }
}
