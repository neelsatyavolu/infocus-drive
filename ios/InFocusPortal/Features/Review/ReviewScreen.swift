import SwiftUI

/// Reviewing one video or image, built for a phone: the player stays at the top with a strip of
/// note markers under it, the notes scroll beneath, and the note box stays at the bottom. Typing
/// pauses the video and holds the moment. On an Initial Cut the bottom bar also carries the
/// package decisions (Needs revisions, Approve, Approve anyway, Unapprove) for whoever's turn it
/// is, and a student whose cut was sent back uploads the revision from here.
struct ReviewScreen: View {
    @Environment(Router.self) private var router
    @Environment(SessionStore.self) private var session
    @Environment(\.portalClient) private var client
    @State private var model: ReviewModel
    @State private var playback = ReviewPlayback()
    @State private var imageData: Data?
    @State private var draftPin: CGPoint?
    @State private var selectedId: String?
    @State private var editing: ReviewComment?
    @State private var editText = ""
    @State private var deleting: ReviewComment?
    @State private var airing = false
    @State private var showResolved = false
    /// Typing a note: the moment is held at `heldTime` and the decisions step aside.
    @State private var typing = false
    @State private var heldTime: Double = 0
    @State private var decision: ReviewDecisionPrompt?
    @State private var deciding = false

    init(projectId: String, mediaId: String, versionId: String?) {
        _model = State(initialValue: ReviewModel(projectId: projectId, mediaId: mediaId, versionId: versionId))
    }

    private var api: ReviewAPI { .resolve(client) }

    var body: some View {
        LoadableView(model.state, retry: { Task { await model.load(api) } }) { detail in
            content(detail)
        }
        .brandBackground()
        .navigationTitle(model.detail?.isInitialCut == true ? "Initial Cut" : model.title ?? "Review")
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .task { if model.state.value == nil { await model.load(api) } }
        .task(id: model.version?.id) { await loadVersion() }
        .onDisappear { playback.pause() }
        .modifier(ReviewDialogs(model: model, api: api, editing: $editing, editText: $editText, deleting: $deleting, airing: $airing))
        .modifier(ReviewDecisionDialogs(prompt: $decision, openNotes: openNoteCount, decide: decide, versionId: model.version?.id))
    }

    private func content(_ detail: ReviewDetail) -> some View {
        VStack(spacing: 0) {
            media(detail)
            if model.version?.isImage == false {
                ReviewNoteMarkers(markers: markers, duration: playback.duration, currentTime: playback.currentTime) { time, noteId in
                    playback.seek(to: time)
                    if let noteId { selectedId = noteId }
                }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        header(detail)
                        comments
                            .padding(.horizontal, Brand.gutter)
                        if let packageReview = detail.packageReview {
                            ReviewPackageCard(review: packageReview, latest: detail.latestVersion)
                                .padding(.horizontal, Brand.gutter)
                        }
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                .refreshable { await model.load(api) }
                .onChange(of: selectedId) { _, id in
                    guard let id else { return }
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .center) }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(detail) }
    }

    @ViewBuilder private func media(_ detail: ReviewDetail) -> some View {
        if let version = model.version {
            if version.isImage {
                ReviewImageView(data: imageData, pins: model.threads.map(\.root).filter { $0.targetType == .framePin },
                                draftPin: $draftPin, selectedId: selectedId, canPin: detail.allowComment)
            } else {
                ReviewVideoView(playback: playback)
            }
        }
    }

    private func header(_ detail: ReviewDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Eyebrow(eyebrow(detail))
                if let version = model.version, detail.packageReview == nil { approval(version, detail: detail) }
            }
            Text(model.title ?? detail.title).headline(.h2)
            HStack(spacing: 12) {
                if detail.versions.count > 1 {
                    Menu {
                        ForEach(detail.versions) { version in
                            Button(version.id == detail.latestVersion?.id ? "Version \(version.versionNumber) (latest)" : "Version \(version.versionNumber)") {
                                model.select(version)
                            }
                        }
                    } label: {
                        Label("Version \(model.version?.versionNumber ?? 1)", systemImage: "chevron.up.chevron.down")
                            .font(.lexend(14, .medium))
                    }
                    .frame(minHeight: 44)
                } else if let version = model.version {
                    Text("Version \(version.versionNumber)").font(.lexend(14, .medium)).foregroundStyle(Brand.secondary)
                }
                if let version = model.version, let latest = detail.latestVersion, latest.id != version.id {
                    Button("Go to latest") { model.select(latest) }
                        .font(.lexend(14, .medium))
                        .foregroundStyle(Brand.green)
                        .frame(minHeight: 44)
                }
                Spacer(minLength: 0)
            }
            if !detail.assignees.isEmpty {
                Label(detail.assignees.joined(separator: ", "), systemImage: "person.2")
                    .font(.small)
                    .foregroundStyle(Brand.secondary)
            }
        }
        .padding(.horizontal, Brand.gutter)
    }

    private func eyebrow(_ detail: ReviewDetail) -> String {
        if detail.isInitialCut, let stage = detail.packageReview.flatMap({ ReviewDecisionLogic.stageEyebrow($0.stage) }) {
            return stage
        }
        return detail.folderName.map { "\(detail.projectName) / \($0)" } ?? detail.projectName
    }

    /// Package reviews are decided in the bar below; other media get the status menu when the Portal allows it.
    @ViewBuilder
    private func approval(_ version: ReviewVersion, detail: ReviewDetail) -> some View {
        let tag = StatusTag(text: ReviewLogic.label(version.approvalStatus),
                            tone: version.approvalStatus == .needsChanges ? .danger : version.approvalStatus == .inReview ? .warning : .success)
        if detail.packageReview == nil && detail.canUpdateApprovalStatus {
            Menu {
                ForEach(ReviewLogic.transitions(from: version.approvalStatus), id: \.self) { status in
                    Button(ReviewLogic.label(status)) {
                        if status == .aired { airing = true } else { Task { await model.setApproval(status, airedAt: nil, api: api) } }
                    }
                }
            } label: {
                HStack(spacing: 4) { tag; Image(systemName: "chevron.down").font(.caption).foregroundStyle(Brand.muted) }
                    .frame(minHeight: 44)
            }
            .accessibilityLabel("Status: \(ReviewLogic.label(version.approvalStatus)). Change status")
        } else {
            tag
        }
    }

    // MARK: Bottom bar

    @ViewBuilder private func bottomBar(_ detail: ReviewDetail) -> some View {
        let actions = ReviewDecisionLogic.actions(detail.packageReview, viewingLatest: model.version?.id == detail.latestVersion?.id)
        let revise = ReviewDecisionLogic.studentMayRevise(isInitialCut: detail.isInitialCut, viewing: model.version,
                                                          latest: detail.latestVersion,
                                                          doesStudentWork: session.user?.doesStudentWork ?? false,
                                                          hasDecision: detail.packageReview?.hasDecision ?? false)
        VStack(alignment: .leading, spacing: 10) {
            if !typing, let status = barStatus(detail, actions: actions, revise: revise) {
                Text(status).font(.small).foregroundStyle(Brand.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !typing && !actions.isEmpty {
                ReviewDecisionButtons(actions: actions, busy: deciding,
                                      onNeedsRevisions: { pauseThen(.needsRevisions) },
                                      onApprove: { pauseThen(.approve) },
                                      onApproveAnyway: { pauseThen(.approveAnyway) },
                                      onUnapprove: { pauseThen(.unapprove) })
            }
            if !typing && revise {
                RevisionUploadButton {
                    await model.load(api)
                    if let latest = model.detail?.latestVersion { model.select(latest) }
                }
            }
            composer(detail)
        }
        .padding(.horizontal, Brand.gutter)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Brand.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Brand.line).frame(height: 1) }
    }

    private func barStatus(_ detail: ReviewDetail, actions: ReviewDecisionLogic.Actions, revise: Bool) -> String? {
        let open = openNoteCount
        let notes = open == 0 ? nil : open == 1 ? "1 open note" : "\(open) open notes"
        if revise { return ["Revisions requested", notes.map { "address the \($0)" }].compactMap { $0 }.joined(separator: ": ") + "." }
        if model.version?.id != detail.latestVersion?.id, detail.packageReview?.hasDecision == true {
            return "You're looking at an older version. Decisions are made on the latest."
        }
        if actions.needsRevisions || actions.approve {
            return ["Your review", notes].compactMap { $0 }.joined(separator: " · ")
        }
        return nil
    }

    @ViewBuilder private func composer(_ detail: ReviewDetail) -> some View {
        if let version = model.version {
            if detail.allowComment {
                ReviewNoteBar(isImage: version.isImage, time: typing ? heldTime : playback.currentTime,
                              draftPin: $draftPin, busy: model.busy,
                              focusChanged: { focused in
                                  if focused {
                                      playback.pause()
                                      heldTime = playback.currentTime
                                  }
                                  withAnimation(.easeOut(duration: 0.2)) { typing = focused }
                              },
                              post: { body, atTime in
                                  let posted = await model.post(body, time: !version.isImage && atTime ? heldTime : nil,
                                                                pin: version.isImage ? draftPin : nil, api: api)
                                  if posted { draftPin = nil }
                                  return posted
                              })
            } else {
                Label("Notes are closed on this review.", systemImage: "lock")
                    .font(.small)
                    .foregroundStyle(Brand.muted)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            }
        }
    }

    private func pauseThen(_ prompt: ReviewDecisionPrompt) {
        playback.pause()
        decision = prompt
    }

    private func decide(_ action: PackageApprovalAction) async throws {
        deciding = true
        defer { deciding = false }
        do {
            try await api.packageApproval(model.mediaId, action)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            await model.load(api)
        } catch {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            throw error
        }
    }

    // MARK: Notes

    private var openNoteCount: Int { model.threads.filter { !$0.root.isResolved }.count }

    private var markers: [ReviewNoteMarkers.Marker] {
        model.threads.compactMap { thread in
            ReviewLogic.seekTime(thread.root, isImage: false).map {
                ReviewNoteMarkers.Marker(id: thread.id, time: $0, resolved: thread.root.isResolved)
            }
        }
    }

    @ViewBuilder private var comments: some View {
        let permissions = model.permissions
        let isImage = model.version?.isImage ?? false
        let all = model.threads
        let resolved = all.count - openNoteCount
        let shown = showResolved ? all : all.filter { !$0.root.isResolved }
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Eyebrow(all.isEmpty ? "Notes" : "Notes · \(openNoteCount) open", color: Brand.muted, size: 11)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if resolved > 0 {
                    Button(showResolved ? "Hide resolved" : "Show resolved (\(resolved))") { showResolved.toggle() }
                        .font(.lexend(14, .medium))
                        .foregroundStyle(Brand.green)
                        .frame(minHeight: 44)
                }
            }
            if all.isEmpty {
                EmptyStateView(title: "No notes yet",
                               message: permissions.canComment ? "Pause where something needs work and leave a note below." : "Nobody left a note on this version.")
            } else if shown.isEmpty {
                Text("Every note on this version is resolved.").font(.small).foregroundStyle(Brand.muted)
            }
            ForEach(shown) { thread in
                ReviewThreadView(
                    thread: thread, number: pinNumber(thread, index: all.firstIndex { $0.id == thread.id } ?? 0),
                    selected: selectedId == thread.id,
                    showsTime: !isImage,
                    canReply: permissions.canComment,
                    canResolve: permissions.canResolve(own: model.isOwn(thread.root)),
                    canDelete: { permissions.canDelete(own: model.isOwn($0)) },
                    canEdit: { permissions.canEdit($0, own: model.isOwn($0)) },
                    onSelect: { select(thread.root) },
                    onReply: { await model.reply(to: thread, $0, api: api) },
                    onResolve: { Task { await model.toggleResolved(thread.root, api: api) } },
                    onEdit: { comment in
                        editText = comment.body
                        editing = comment
                    },
                    onDelete: { deleting = $0 }
                )
                .id(thread.id)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            if !SampleMode.isOn {
                Menu {
                    if let row = model.detail?.packageReview?.rowId, session.user?.isProducer == true {
                        Button {
                            playback.pause()
                            router.push(.work(.group(rowId: row, stage: GroupStage.initialCut.rawValue)))
                        } label: { Label("Open in Groups", systemImage: "person.3") }
                    }
                    Button {
                        playback.pause()
                        router.openPortal(ReviewLogic.reviewPath(projectId: model.projectId, mediaId: model.mediaId,
                                                                 versionId: model.version?.id), title: model.title)
                    } label: { Label("Open on the Portal", systemImage: "safari") }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("More")
            }
        }
    }

    private func pinNumber(_ thread: ReviewLogic.Thread, index: Int) -> Int {
        let pins = model.threads.filter { $0.root.targetType == .framePin }
        return (pins.firstIndex { $0.id == thread.id } ?? index) + 1
    }

    private func select(_ comment: ReviewComment) {
        selectedId = comment.id
        if let time = ReviewLogic.seekTime(comment, isImage: model.version?.isImage ?? false) { playback.seek(to: time) }
    }

    private func loadVersion() async {
        guard let version = model.version else { return }
        draftPin = nil
        if version.isImage {
            playback.teardown()
            imageData = nil
            imageData = try? await api.image(model.mediaId, version.id)
        } else {
            await playback.load(mediaId: model.mediaId, version: version, api: api)
        }
    }
}

/// Edit and delete confirmations, the aired date, and errors.
private struct ReviewDialogs: ViewModifier {
    let model: ReviewModel
    let api: ReviewAPI
    @Binding var editing: ReviewComment?
    @Binding var editText: String
    @Binding var deleting: ReviewComment?
    @Binding var airing: Bool

    func body(content: Content) -> some View {
        content
            .alert("Edit comment", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
                TextField("Comment", text: $editText)
                Button("Cancel", role: .cancel) {}
                Button("Save") { if let comment = editing { Task { await model.edit(comment, to: editText, api: api) } } }
            }
            .confirmationDialog("Delete this comment?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { comment in
                Button("Delete", role: .destructive) { Task { await model.delete(comment, api: api) } }
            } message: { comment in
                Text(comment.isReply ? "The reply is removed." : "Its replies are removed too.")
            }
            .sheet(isPresented: $airing) {
                AiredDateSheet { date in Task { await model.setApproval(.aired, airedAt: date, api: api) } }
            }
            .alert("Couldn't finish that", isPresented: Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.actionError ?? "")
            }
    }
}
