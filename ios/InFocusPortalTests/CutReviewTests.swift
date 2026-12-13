import XCTest
@testable import InFocusPortal

/// The phone review of an Initial Cut: which decisions the bottom bar offers, the request each
/// one sends, when a student may upload a revision there, and the note markers under the player.
final class CutReviewTests: XCTestCase {
    private func review(stage: String = "ASSOCIATE_REVIEW", submit: Bool = true, approve: Bool = true,
                        unapprove: Bool = false, anyway: Bool = false, awaiting: Bool = false) throws -> ReviewDetail.PackageReview {
        let json = """
        {"rowId":"r1","stage":"\(stage)","canSubmitReview":\(submit),"canApprove":\(approve),"canUnapprove":\(unapprove),
         "canApproveAnyway":\(anyway),"awaitingRevisedInitialCut":\(awaiting),"remainingExecutiveSignoffs":null}
        """
        return try PortalJSON.decoder().decode(ReviewDetail.PackageReview.self, from: Data(json.utf8))
    }

    // MARK: Decisions

    func testTheReviewerWhoseTurnItIsGetsBothDecisions() throws {
        let actions = ReviewDecisionLogic.actions(try review(), viewingLatest: true)
        XCTAssertEqual(actions, .init(needsRevisions: true, approve: true))
        XCTAssertFalse(actions.isEmpty)
    }

    func testDecisionsOnlyOnTheLatestVersion() throws {
        XCTAssertTrue(ReviewDecisionLogic.actions(try review(), viewingLatest: false).isEmpty)
        XCTAssertTrue(ReviewDecisionLogic.actions(nil, viewingLatest: true).isEmpty)
    }

    func testNoSendBackWhileWaitingForTheRevisedUpload() throws {
        let actions = ReviewDecisionLogic.actions(try review(awaiting: true), viewingLatest: true)
        XCTAssertFalse(actions.needsRevisions)
        XCTAssertTrue(actions.approve)
    }

    func testApproveAnywayAndUnapproveFollowThePortal() throws {
        let actions = ReviewDecisionLogic.actions(try review(submit: false, approve: false, unapprove: true, anyway: true),
                                                  viewingLatest: true)
        XCTAssertEqual(actions, .init(approveAnyway: true, unapprove: true))
    }

    func testStageEyebrows() {
        XCTAssertEqual(ReviewDecisionLogic.stageEyebrow("ASSOCIATE_REVIEW"), "Stage 1 · Producer")
        XCTAssertEqual(ReviewDecisionLogic.stageEyebrow("EXECUTIVE_REVIEW"), "Stage 3 · Executives")
        XCTAssertEqual(ReviewDecisionLogic.stageEyebrow("DRAFT"), "Sent back")
        XCTAssertNil(ReviewDecisionLogic.stageEyebrow("SOMETHING_NEW"))
    }

    func testSendBackMessageCountsOpenNotes() {
        XCTAssertTrue(ReviewDecisionLogic.sendBackMessage(openNotes: 0).hasPrefix("You haven't left any notes"))
        XCTAssertTrue(ReviewDecisionLogic.sendBackMessage(openNotes: 1).contains("your 1 open note "))
        XCTAssertTrue(ReviewDecisionLogic.sendBackMessage(openNotes: 4).contains("your 4 open notes"))
    }

    // MARK: Requests

    private func body(_ action: PackageApprovalAction) throws -> [String: AnyHashable] {
        let data = try JSONEncoder().encode(action)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: AnyHashable])
    }

    func testEachDecisionSendsTheWebReviewsBody() throws {
        XCTAssertEqual(try body(.submitReview(versionId: "v2")), ["action": "SUBMIT_REVIEW", "mediaVersionId": "v2"])
        XCTAssertEqual(try body(.approve(note: "Great pacing.", versionId: "v2")),
                       ["action": "DECIDE", "approved": true, "note": "Great pacing.", "mediaVersionId": "v2"])
        XCTAssertEqual(try body(.approve(note: nil, versionId: nil)), ["action": "DECIDE", "approved": true])
        XCTAssertEqual(try body(.approveAnyway), ["action": "APPROVE_ANYWAY"])
        XCTAssertEqual(try body(.unapprove), ["action": "UNAPPROVE"])
    }

    func testDecisionPostsToPackageApproval() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let client = PortalClient(portal: URL(string: "https://portal.example.edu")!, session: URLSession(configuration: config),
                                  cookies: { [] }, onUnauthorized: {})
        StubProtocol.handler = { _ in (200, Data(#"{"data":{}}"#.utf8)) }
        defer {
            StubProtocol.handler = nil
            StubProtocol.lastRequest = nil
        }
        try await ReviewAPI.live(client).packageApproval("m1", .submitReview(versionId: "v2"))
        let request = try XCTUnwrap(StubProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/media/m1/package-approval")
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: String])
        XCTAssertEqual(sent, ["action": "SUBMIT_REVIEW", "mediaVersionId": "v2"])
    }

    // MARK: Student revisions

    func testAStudentRevisesTheNewestSentBackCut() throws {
        let detail = try ReviewDetailTests.detail()
        let latest = try XCTUnwrap(detail.latestVersion)
        let older = detail.versions[1]
        XCTAssertEqual(older.approvalStatus, .needsChanges)
        // The newest version is in review, not sent back: no upload.
        XCTAssertFalse(ReviewDecisionLogic.studentMayRevise(isInitialCut: true, viewing: latest, latest: latest,
                                                            doesStudentWork: true, hasDecision: false))
        // A sent-back version that isn't the newest: no upload either.
        XCTAssertFalse(ReviewDecisionLogic.studentMayRevise(isInitialCut: true, viewing: older, latest: latest,
                                                            doesStudentWork: true, hasDecision: false))
        // The newest is sent back: upload, unless this person reviews it or isn't on the package.
        XCTAssertTrue(ReviewDecisionLogic.studentMayRevise(isInitialCut: true, viewing: older, latest: older,
                                                           doesStudentWork: true, hasDecision: false))
        XCTAssertFalse(ReviewDecisionLogic.studentMayRevise(isInitialCut: true, viewing: older, latest: older,
                                                            doesStudentWork: true, hasDecision: true))
        XCTAssertFalse(ReviewDecisionLogic.studentMayRevise(isInitialCut: true, viewing: older, latest: older,
                                                            doesStudentWork: false, hasDecision: false))
        XCTAssertFalse(ReviewDecisionLogic.studentMayRevise(isInitialCut: false, viewing: older, latest: older,
                                                            doesStudentWork: true, hasDecision: false))
    }

    // MARK: Note markers and the time chip

    func testATapNearAMarkerJumpsToThatNote() {
        let markers = [ReviewNoteMarkers.Marker(id: "a", time: 10, resolved: false),
                       ReviewNoteMarkers.Marker(id: "b", time: 50, resolved: true)]
        // 100 s across 300 pt: a is at 30 pt, b at 150 pt.
        XCTAssertEqual(ReviewNoteMarkers.nearest(markers, to: 40, width: 300, duration: 100)?.id, "a")
        XCTAssertEqual(ReviewNoteMarkers.nearest(markers, to: 160, width: 300, duration: 100)?.id, "b")
        XCTAssertNil(ReviewNoteMarkers.nearest(markers, to: 90, width: 300, duration: 100), "too far from both: seek instead")
        XCTAssertNil(ReviewNoteMarkers.nearest(markers, to: 30, width: 300, duration: 0), "no length yet")
    }

    func testShortTimecode() {
        XCTAssertEqual(ReviewNoteBar.short(0), "0:00")
        XCTAssertEqual(ReviewNoteBar.short(65.9), "1:05")
        XCTAssertEqual(ReviewNoteBar.short(3_725), "1:02:05")
        XCTAssertEqual(ReviewNoteBar.short(.nan), "0:00")
    }

    // MARK: Approval path

    func testApprovalStepsMapToTheStepList() {
        let steps = GroupReviewLogic.approvalPath(approvalStage: "ADVISER_REVIEW", hasMedia: true, needsRevisions: true,
                                                  awaitingRevisedInitialCut: false, remainingExecutiveSignoffs: nil)
            .map(\.listStep)
        XCTAssertEqual(steps.map(\.state), [.done, .blocked, .upcoming])
        XCTAssertNil(steps[0].tag, "a done step shows its check, not a tag")
        XCTAssertEqual(steps[1].tag, "Needs revisions")
    }
}
