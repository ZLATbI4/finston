import FinstonCore
import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ReceiptDraft: Identifiable, Sendable {
    let id = UUID()
    let jpeg: Data
}

struct ReceiptEditor: View {
    @Environment(\.ledgerTheme) private var theme
    let fileStore: ReceiptFileStore
    let saved: [ReceiptAttachment]
    @Binding var additions: [ReceiptDraft]
    @Binding var removals: Set<UUID>
    @Binding var loading: Bool
    @State private var selection: [PhotosPickerItem] = []
    @State private var readError = false

    private struct Photo: Identifiable {
        let id: UUID
        let bytes: Data?
        let file: URL?
    }

    private var photos: [Photo] {
        saved.filter { !removals.contains($0.id) }.map { Photo(id: $0.id, bytes: nil, file: fileStore.url(for: $0.id)) }
            + additions.map { Photo(id: $0.id, bytes: $0.jpeg, file: nil) }
    }

    var body: some View {
        Section("receipt.title") {
            if !photos.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 12) {
                        ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                            VStack(alignment: .center, spacing: 4) {
                                NavigationLink {
                                    ReceiptPreview(bytes: photo.bytes, file: photo.file)
                                } label: {
                                    ReceiptImage(bytes: photo.bytes, file: photo.file)
                                        .frame(width: 86, height: 86)
                                        .background(theme.background)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(L.format("receipt.photo", index + 1))
                                .accessibilityIdentifier("receipt-photo")
                                Button(role: .destructive) { remove(photo.id) } label: {
                                    Image(systemName: "trash")
                                        .frame(width: 44, height: 44)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel(L.format("receipt.remove.photo", index + 1))
                                .accessibilityIdentifier("receipt-remove")
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .ledgerRow()
            }
            PhotosPicker(selection: $selection, selectionBehavior: .ordered, matching: .images, photoLibrary: .shared()) {
                Label("receipt.add", systemImage: "photo")
                    .frame(minHeight: 44)
            }
            .ledgerAction()
            .disabled(loading)
            .accessibilityIdentifier("receipt-add")
            .ledgerRow()
            if loading { ProgressView("receipt.loading").ledgerRow() }
            if readError {
                Text("receipt.read.error").font(.caption).ledgerSecondary().ledgerRow()
            }
        }
        .task(id: selection) {
            guard !selection.isEmpty else { return }
            loading = true
            readError = false
            defer {
                loading = false
                if !Task.isCancelled { selection = [] }
            }
            for item in selection {
                do {
                    guard let source = try await item.loadTransferable(type: Data.self) else {
                        readError = true
                        continue
                    }
                    let jpeg = await Task.detached(priority: .userInitiated) { Self.prepare(source) }.value
                    try Task.checkCancellation()
                    if let jpeg { additions.append(ReceiptDraft(jpeg: jpeg)) }
                    else { readError = true }
                } catch {
                    if Task.isCancelled { return }
                    readError = true
                }
            }
        }
    }

    private func remove(_ id: UUID) {
        if additions.contains(where: { $0.id == id }) { additions.removeAll { $0.id == id } }
        else { removals.insert(id) }
    }

    nonisolated private static func prepare(_ bytes: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2_400
              ] as CFDictionary) else { return nil }
        for quality in [0.87, 0.72, 0.52] {
            let bytes = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil) else {
                return nil
            }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            if CGImageDestinationFinalize(destination), bytes.length <= ReceiptFileStore.maximumImageBytes {
                return bytes as Data
            }
        }
        return nil
    }
}

private struct ReceiptImage: View {
    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?
    @State private var loaded = false
    let bytes: Data?
    let file: URL?
    var preview = false

    var body: some View {
        let maximumPixels = preview ? 2_400 : Int((86 * displayScale).rounded(.up))
        Group {
            if let image {
                Image(image, scale: displayScale, label: Text("receipt.preview")).resizable().scaledToFit()
                    .accessibilityIdentifier(preview ? "receipt-image" : "")
                    .accessibilityHidden(!preview)
            } else if loaded {
                Image(systemName: "photo.badge.exclamationmark")
                    .ledgerSecondary()
                    .accessibilityLabel("receipt.unavailable")
            } else {
                ProgressView().controlSize(.small).accessibilityHidden(!preview)
            }
        }
        .task(id: maximumPixels) {
            let decoded = await Task.detached(priority: .userInitiated) {
                Self.decode(bytes: bytes, file: file, maximumPixels: maximumPixels)
            }.value
            guard !Task.isCancelled else { return }
            image = decoded
            loaded = true
        }
    }

    nonisolated private static func decode(bytes: Data?, file: URL?, maximumPixels: Int) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        let source = bytes.flatMap { CGImageSourceCreateWithData($0 as CFData, sourceOptions) }
            ?? file.flatMap { CGImageSourceCreateWithURL($0 as CFURL, sourceOptions) }
        guard let source else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixels
        ] as CFDictionary)
    }
}

private struct ReceiptPreview: View {
    let bytes: Data?
    let file: URL?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ReceiptImage(bytes: bytes, file: file, preview: true)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ledgerBackground()
            .navigationTitle("receipt.preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("done") { dismiss() }.accessibilityIdentifier("receipt-preview-done")
                }
            }
    }
}
