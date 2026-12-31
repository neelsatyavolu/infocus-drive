import SwiftUI

/// The body of `POST api/media/<id>/package-approval`: the web review's package decisions.
enum PackageApprovalAction: Encodable, Equatable, Sendable {
    /// Needs revisions: the group gets the review's notes and uploads a new version.
    case submitReview(versionId: String?)
    /// Approve this stage, with an optional note to the group.
    case approve(note: String?, versionId: String?)
    case approveAnyway
    case unapprove

    private enum Keys: String, CodingKey { case action, approved, note, mediaVersionId }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        switch self {
        case .submitReview(let versionId):
            try container.encode("SUBMIT_REVIEW", forKey: .action)
            try container.encodeIfPresent(versionId, forKey: .mediaVersionId)
        case .approve(let note, let versionId):
            try container.encode("DECIDE", forKey: .action)
            try container.encode(true, forKey: .approved)
            try container.encodeIfPresent(note, forKey: .note)
            try container.encodeIfPresent(versionId, forKey: .mediaVersionId)
        case .approveAnyway:
            try container.encode("APPROVE_ANYWAY", forKey: .action)
        case .unapprove:
            try container.encode("UNAPPROVE", forKey: .action)
        }
    }
}

/// What the bottom bar of a cut's review offers, from the Portal's package-review permissions.
enum ReviewDecisionLogic {
    struct Actions: Equatable {
        var needsRevisions = false
        var approve = false
        var approveAnyway = false
        var unapprove = false

        var isEmpty: Bool { !(needsRevisions || approve || approveAnyway || unapprove) }
    }

    /// Decisions apply to the newest version only; older versions are for comparing.
    static func actions(_ review: ReviewDetail.PackageReview?, viewingLatest: Bool) -> Actions {
        guard let review, viewingLatest else { return Actions() }
        return Actions(needsRevisions: review.canSubmitReview && review.awaitingRevisedInitialCut != true,
                       approve: review.canApprove,
                       approveAnyway: review.canApproveAnyway == true,
                       unapprove: review.canUnapprove == true)
    }

    /// The review's eyebrow: the stage in a word or two (the approval path below has the rest).
    static func stageEyebrow(_ stage: String) -> String? {
        switch stage {
        case "ASSOCIATE_REVIEW": "Stage 1 · Producer"
        case "ADVISER_REVIEW": "Stage 2 · Adviser"
        case "EXECUTIVE_REVIEW": "Stage 3 · Executives"
        case "APPROVED": "Approved"
        case "DRAFT": "Sent back"
        default: nil
        }
    }

    /// The "send back" confirmation, which says how many notes go with it.
    static func sendBackMessage(openNotes: Int) -> String {
        switch openNotes {
        case 0: "You haven't left any notes on this version. The group sees the cut was sent back and uploads a new version."
        case 1: "The group gets your 1 open note and uploads a new version. The same stage reviews it again."
        default: "The group gets your \(openNotes) open notes and uploads a new version. The same stage reviews it again."
        }
    }

    /// A student on the package may upload a revision straight from the review when the newest
    /// Initial Cut was sent back. The Portal checks again (`canUpload`) before the upload starts.
    static func studentMayRevise(isInitialCut: Bool, viewing: ReviewVersion?, latest: ReviewVersion?,
                                 doesStudentWork: Bool, hasDecision: Bool) -> Bool {
        guard isInitialCut, doesStudentWork, !hasDecision, let viewing, let latest, viewing.id == latest.id else { return false }
        return latest.approvalStatus == .needsChanges
    }
}

/// The review's decision row: Needs revisions and Approve for the reviewer whose turn it is,
/// or Approve anyway / Unapprove when the Portal allows them.
struct ReviewDecisionButtons: View {
    let actions: ReviewDecisionLogic.Actions
    let busy: Bool
    let onNeedsRevisions: () -> Void
    let onApprove: () -> Void
    let onApproveAnyway: () -> Void
    let onUnapprove: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            if actions.needsRevisions || actions.approve {
                HStack(spacing: 10) {
                    if actions.needsRevisions {
                        Button(action: onNeedsRevisions) {
                            Label("Needs revisions", systemImage: "arrow.uturn.backward")
                        }
                        .buttonStyle(.brandSecondary)
                        .accessibilityLabel("Submit review, needs revisions")
                    }
                    if actions.approve {
                        Button(action: onApprove) {
                            if busy { ProgressView().tint(Brand.onPrimary) } else { Label("Approve", systemImage: "checkmark") }
                        }
                        .buttonStyle(.brandPrimary)
                    }
                }
            }
            if actions.approveAnyway || actions.unapprove {
                HStack(spacing: 10) {
                    if actions.approveAnyway {
                        Button("Approve anyway", action: onApproveAnyway)
                            .buttonStyle(.brandSecondary)
                            .accessibilityHint("Sends the latest version to Stage 2 without a new upload")
                    }
                    if actions.unapprove {
                        Button("Unapprove", action: onUnapprove).buttonStyle(.brandSecondary)
                    }
                }
            }
        }
        .disabled(busy)
    }
}

/// Which decision is being confirmed.
enum ReviewDecisionPrompt: String, Identifiable {
    case needsRevisions, approve, approveAnyway, unapprove
    var id: String { rawValue }
}

/// The confirmations before a decision goes to the Portal: the send-back says how many notes
/// go with it, Approve takes an optional note, and the other two confirm what they undo.
struct ReviewDecisionDialogs: ViewModifier {
    @Binding var prompt: ReviewDecisionPrompt?
    let openNotes: Int
    let decide: (PackageApprovalAction) async throws -> Void
    /// The version on screen, which the decision is about.
    var versionId: String?

    @State private var error: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Send back for revisions?", isPresented: isShowing(.needsRevisions), titleVisibility: .visible) {
                Button("Submit review") { run(.submitReview(versionId: versionId)) }
            } message: {
                Text(ReviewDecisionLogic.sendBackMessage(openNotes: openNotes))
            }
            .sheet(isPresented: isShowing(.approve)) {
                DecisionSheet(stageTitle: "Initial Cut") { note in
                    let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
                    try await decide(.approve(note: trimmed.isEmpty ? nil : trimmed, versionId: versionId))
                }
            }
            .confirmationDialog("Approve anyway?", isPresented: isShowing(.approveAnyway), titleVisibility: .visible) {
                Button("Send to Stage 2") { run(.approveAnyway) }
            } message: {
                Text(GroupReviewLogic.approveAnywayConfirm)
            }
            .confirmationDialog("Withdraw your approval?", isPresented: isShowing(.unapprove), titleVisibility: .visible) {
                Button("Unapprove") { run(.unapprove) }
            } message: {
                Text("The package goes back to this stage. Later approvals are cleared.")
            }
            .alert("Couldn't save that decision", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
    }

    private func isShowing(_ which: ReviewDecisionPrompt) -> Binding<Bool> {
        Binding(get: { prompt == which }, set: { if !$0, prompt == which { prompt = nil } })
    }

    private func run(_ action: PackageApprovalAction) {
        Task {
            do { try await decide(action) } catch { self.error = Loadable<Void>.message(for: error) }
        }
    }
}
