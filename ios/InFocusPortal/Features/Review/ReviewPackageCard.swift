import SwiftUI

/// An Initial Cut's approval path on its review: Stage 1 producer → Stage 2 adviser → Stage 3
/// executives. The decisions themselves sit in the review's bottom bar.
struct ReviewPackageCard: View {
    let review: ReviewDetail.PackageReview
    let latest: ReviewVersion?

    private var steps: [GroupReviewLogic.ApprovalStep] {
        GroupReviewLogic.approvalPath(approvalStage: review.stage, hasMedia: true,
                                      needsRevisions: latest?.approvalStatus == .needsChanges,
                                      awaitingRevisedInitialCut: review.awaitingRevisedInitialCut ?? false,
                                      remainingExecutiveSignoffs: review.remainingExecutiveSignoffs)
    }

    var body: some View {
        Panel(title: "Approval path") {
            StepList(steps: steps.map(\.listStep))
        }
    }
}
