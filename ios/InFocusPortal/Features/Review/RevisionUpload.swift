import PhotosUI
import SwiftUI

/// A student's revised Initial Cut, uploaded from the review where the notes are: pick a video
/// from Photos or Files, it streams to InFocus Drive as the next version, and the review reloads
/// on it. The Portal decides whether this person may upload (`canUpload` on the stage).
struct RevisionUploadButton: View {
    /// Called after the new version is uploaded, to reload the review.
    let uploaded: () async -> Void

    @Environment(\.portalClient) private var client
    @State private var uploader = StageUploader()
    @State private var choosing = false
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var checking = false
    @State private var problem: String?

    private var api: WorkAPI { workAPI(client) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !uploader.isBusy {
                Button {
                    choosing = true
                } label: {
                    if checking { ProgressView().tint(Brand.onPrimary) } else { Label("Upload revision", systemImage: "arrow.up.circle") }
                }
                .buttonStyle(.brandPrimary)
                .disabled(checking)
            }
            if uploader.phase != .idle {
                UploadProgressCard(uploader: uploader)
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.circle").font(.small).foregroundStyle(Brand.danger)
            }
        }
        .confirmationDialog("Upload your revised cut", isPresented: $choosing, titleVisibility: .visible) {
            Button("Choose from Photos") { showPhotos = true }
            Button("Choose from Files") { showFiles = true }
        } message: {
            Text("It goes up as the next version, and the same stage reviews it again.")
        }
        .photosPicker(isPresented: $showPhotos, selection: $picked, maxSelectionCount: 1, matching: .videos)
        .onChange(of: picked) { _, items in
            guard let item = items.first else { return }
            picked = []
            Task { await fromPhotos(item) }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.movie, .video, .audiovisualContent]) { result in
            guard case .success(let url) = result else { return }
            Task { await fromFiles(url) }
        }
    }

    private func fromPhotos(_ item: PhotosPickerItem) async {
        guard let movie = try? await item.loadTransferable(type: PickedMovie.self) else {
            problem = "That video couldn't be read from Photos."
            return
        }
        let ext = movie.url.pathExtension.isEmpty ? "mov" : movie.url.pathExtension
        await upload(StageUploadFile(url: movie.url, name: "initial-cut-\(Int(Date().timeIntervalSince1970)).\(ext)"))
    }

    private func fromFiles(_ url: URL) async {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(url.pathExtension)
        do {
            try FileManager.default.copyItem(at: url, to: copy)
        } catch {
            problem = "Couldn't read \(url.lastPathComponent)."
            return
        }
        await upload(StageUploadFile(url: copy, name: url.lastPathComponent))
    }

    /// Asks the Portal for the stage first, so the version number and the upload rule are current.
    private func upload(_ file: StageUploadFile) async {
        problem = nil
        checking = true
        let view: StageView
        do {
            view = try await api.stage(StudentStage.initialCut.rawValue, nil, nil)
        } catch {
            checking = false
            problem = Loadable<Void>.message(for: error)
            return
        }
        checking = false
        guard let row = view.row, view.canUpload else {
            problem = "Uploads aren't open for this Initial Cut right now."
            return
        }
        let next = ((view.media ?? []).first?.versionNumber ?? 0) + 1
        let done = await uploader.uploadBatch([file], api: api) { file, _ in
            StageUploadRequest(rowId: row.id, stage: .initialCut, title: StageGuide.cutTitle(version: next),
                               fileName: String(file.name.prefix(255)))
        }
        if done > 0 { await uploaded() }
    }
}
