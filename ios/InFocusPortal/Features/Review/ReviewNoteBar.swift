import SwiftUI

/// The note box pinned under a review: one line that grows, a time chip, and Send. Starting to
/// type pauses the video and holds the moment, so the note lands where the reviewer stopped.
struct ReviewNoteBar: View {
    let isImage: Bool
    /// The playhead while not typing; the held moment while typing.
    let time: Double
    @Binding var draftPin: CGPoint?
    let busy: Bool
    /// Typing began (pause and hold the moment) or ended.
    let focusChanged: (Bool) -> Void
    let post: (_ body: String, _ atTime: Bool) async -> Bool

    @State private var text = ""
    @State private var atTime = true
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            chip
            TextField(isImage ? "Add a note" : "Add a note at this moment", text: $text, axis: .vertical)
                .lineLimit(1...4)
                .font(.bodyText)
                .focused($focused)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(minHeight: 44)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: Brand.radius))
                .overlay(RoundedRectangle(cornerRadius: Brand.radius).strokeBorder(focused ? Brand.green : Brand.control, lineWidth: focused ? 2 : 1))
            Button {
                Task {
                    if await post(text, atTime) {
                        text = ""
                        focused = false
                    }
                }
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: Brand.radius).fill(Brand.primary)
                    if busy {
                        ProgressView().tint(Brand.onPrimary)
                    } else {
                        Image(systemName: "arrow.up").font(.system(size: 17, weight: .semibold)).foregroundStyle(Brand.onPrimary)
                    }
                }
                .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(busy || ReviewLogic.cleanComment(text) == nil)
            .opacity(ReviewLogic.cleanComment(text) == nil ? 0.45 : 1)
            .accessibilityLabel("Post note")
        }
        .onChange(of: focused) { _, now in focusChanged(now) }
    }

    @ViewBuilder private var chip: some View {
        if isImage {
            if draftPin != nil {
                Button { draftPin = nil } label: {
                    chipLabel(icon: "mappin", text: "Pin", on: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pinned to the image. Remove pin")
            } else {
                chipLabel(icon: "mappin", text: "Tap", on: false)
                    .accessibilityLabel("Tap the image to pin your note")
            }
        } else {
            Button { atTime.toggle() } label: {
                chipLabel(icon: atTime ? "clock" : "text.bubble", text: atTime ? ReviewNoteBar.short(time) : "General", on: atTime, mono: atTime)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(atTime ? "Note at \(ReviewLogic.timecode(time))" : "General note")
            .accessibilityHint("Switches between a note at this moment and a general note")
        }
    }

    private func chipLabel(icon: String, text: String, on: Bool, mono: Bool = false) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold))
            Text(text).font(mono ? .mono(13, .medium) : .lexend(13, .medium)).monospacedDigit()
        }
        .foregroundStyle(on ? Brand.green : Brand.muted)
        .padding(.horizontal, 10)
        .frame(minWidth: 64, minHeight: 44)
        .background(on ? Brand.selected : Brand.raised, in: RoundedRectangle(cornerRadius: Brand.radius))
    }

    /// `1:05` or `1:02:05`: short enough for the chip; the note itself keeps the full timecode.
    static func short(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.isFinite ? seconds : 0))
        let hours = total / 3_600, minutes = (total % 3_600) / 60, secs = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, secs) : String(format: "%d:%02d", minutes, secs)
    }
}

/// The strip under the player: where the playhead is, and a tick for every timed note (open in
/// green, resolved in grey). Tapping near a tick jumps to that note; elsewhere it seeks there.
/// VoiceOver uses the notes list instead, which seeks the same way.
struct ReviewNoteMarkers: View {
    struct Marker: Hashable, Identifiable {
        let id: String
        let time: Double
        let resolved: Bool
    }

    let markers: [Marker]
    let duration: Double
    let currentTime: Double
    let seek: (_ seconds: Double, _ noteId: String?) -> Void

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Rectangle().fill(Brand.line).frame(height: 2)
                Rectangle().fill(Brand.green).frame(width: x(currentTime, width), height: 2)
                ForEach(markers) { marker in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(marker.resolved ? Brand.muted : Brand.green)
                        .frame(width: 3, height: 12)
                        .offset(x: x(marker.time, width) - 1.5)
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { tap in
                guard duration > 0, width > 0 else { return }
                if let near = ReviewNoteMarkers.nearest(markers, to: tap.location.x, width: width, duration: duration) {
                    seek(near.time, near.id)
                } else {
                    seek(Double(tap.location.x / width) * duration, nil)
                }
            })
        }
        .frame(height: 28)
        .padding(.horizontal, Brand.gutter)
        .background(Brand.background)
        .accessibilityHidden(true)
    }

    private func x(_ time: Double, _ width: CGFloat) -> CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(min(max(time / duration, 0), 1)) * width
    }

    /// The marker within 22pt of a tap (half a touch target), closest first.
    static func nearest(_ markers: [Marker], to tapX: CGFloat, width: CGFloat, duration: Double) -> Marker? {
        guard duration > 0, width > 0 else { return nil }
        return markers
            .map { ($0, abs(CGFloat($0.time / duration) * width - tapX)) }
            .filter { $0.1 <= 22 }
            .min { $0.1 < $1.1 }?.0
    }
}
