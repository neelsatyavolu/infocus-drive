import AVKit
import SwiftUI

/// "Where it stands" (the web's `WhereItStands`): the next-step sentence, the Initial Cut approval
/// path, then the stage's upload rule (or the Final Cut once-only warning), on the accent plate.
struct WhereItStandsCard: View {
    let nextStep: String
    var approvalSteps: [StageGuide.ApprovalStep]?
    var rule: String?
    var warning: String?

    var body: some View {
        Panel(title: "Where it stands", accent: true) {
            VStack(alignment: .leading, spacing: 16) {
                Text(nextStep).font(.bodyText).foregroundStyle(Brand.foreground).fixedSize(horizontal: false, vertical: true)
                if let approvalSteps {
                    VStack(alignment: .leading, spacing: 10) {
                        Eyebrow("Approval path", color: Brand.muted, size: 11)
                        StepList(steps: approvalSteps.map(\.listStep))
                    }
                }
                if let rule {
                    Text(rule).font(.small).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
                }
                if let warning {
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .font(.small)
                        .foregroundStyle(Brand.warning)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Brand.warningTint, in: RoundedRectangle(cornerRadius: Brand.radius))
                }
            }
        }
    }
}

/// One clip or cut: poster, title, tags. Tapping plays it (or opens the clip with its notes).
struct StudentMediaRow: View {
    let media: StageMedia
    var result: (label: String, tone: StatusTag.Tone)?
    var current = false
    /// Set while picking clips to download: the tap ticks instead of opening.
    var ticked: Bool?
    /// The tap opens the cut's review (notes and decisions) rather than only playing it.
    var opensReview = false
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                poster
                    .frame(width: 112, height: 63)
                    .clipShape(RoundedRectangle(cornerRadius: Brand.tagRadius))
                VStack(alignment: .leading, spacing: 6) {
                    Text(media.title)
                        .font(.lexend(15, .medium))
                        .foregroundStyle(Brand.foreground)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    FlowTags(media: media, result: result, current: current)
                }
                Spacer(minLength: 0)
                if let ticked {
                    ClipTick(ticked: ticked, enabled: media.isReady)
                } else {
                    Image(systemName: opensReview ? "text.bubble" : media.playbackUrl == nil ? "film" : "play.circle.fill")
                        .font(.system(size: opensReview ? 20 : 26))
                        .foregroundStyle(media.playbackUrl == nil ? Brand.muted : Brand.green)
                        .accessibilityHidden(true)
                }
            }
            .card(padding: 12)
        }
        .buttonStyle(.plain)
        .disabled(ticked != nil && !media.isReady)
        .opacity(ticked != nil && !media.isReady ? 0.5 : 1)
        .accessibilityLabel(ClipTick.accessibilityLabel(media, ticked: ticked))
        .accessibilityAddTraits(ticked == true ? .isSelected : [])
    }

    @ViewBuilder private var poster: some View {
        if let url = media.thumbnailUrl {
            AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Brand.raised }
        } else {
            ZStack {
                Brand.raised
                Image(systemName: "film").foregroundStyle(Brand.muted)
            }
        }
    }
}

private struct FlowTags: View {
    let media: StageMedia
    let result: (label: String, tone: StatusTag.Tone)?
    let current: Bool

    var body: some View {
        // One row when the tags fit, otherwise stacked, so no tag is cut short.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { tags }
            VStack(alignment: .leading, spacing: 4) { tags }
        }
    }

    @ViewBuilder private var tags: some View {
        if current { StatusTag(text: "Current", tone: .success).fixedSize() }
        if let result { StatusTag(text: result.label, tone: result.tone).fixedSize() }
        if !media.isReady {
            StatusTag(text: StageGuide.mediaStatusLabel(media.status), tone: media.status == "FAILED" ? .danger : .neutral).fixedSize()
        }
        if media.commentCount > 0 {
            Label("\(media.commentCount)", systemImage: "text.bubble")
                .font(.mono(12))
                .foregroundStyle(Brand.muted)
                .accessibilityLabel("\(media.commentCount) comments")
        }
    }
}

/// One A-roll/B-roll clip: the video, then the producer's notes on that clip.
struct ClipScreen: View {
    let media: StageMedia
    let rowId: String
    let api: WorkAPI
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var downloader = FootageDownloader()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ZStack {
                        Color.black
                        if let player {
                            VideoPlayer(player: player).quietsSeasonDecor()
                        } else {
                            Text("This clip isn't ready to play yet.").font(.small).foregroundStyle(Brand.onBrand)
                        }
                    }
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: Brand.radius))
                    if let roll = media.rollLabel { StatusTag(text: roll) }
                    DownloadOriginalButton(rowId: rowId, clip: media, downloader: downloader)
                    StageCommentsSection(rowId: rowId, stage: StudentStage.aRoll.rawValue, canPost: false, api: api, clipId: media.id)
                }
                .padding(Brand.gutter)
            }
            .brandBackground()
            .navigationTitle(media.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
        }
        .onAppear {
            guard player == nil, let url = media.playbackUrl else { return }
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            player = AVPlayer(url: url)
        }
        .onDisappear {
            player?.pause()
            downloader.cancel()
        }
    }
}
