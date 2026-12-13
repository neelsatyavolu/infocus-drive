import SwiftUI

/// "Cycle 2 ⌄": which cycle My package and its stages show (the web's `CycleSwitch`). The Portal
/// lists every cycle this semester the student was on, plus any whose Final Cut is still owed,
/// as `cycleChoices`; with one choice there is nothing to switch and the menu stays hidden.
struct CycleSwitchMenu: View {
    let choices: [Int]
    let current: Int
    var busy = false
    /// The chip outline; off in a toolbar, which draws its own.
    var bordered = true
    let pick: (Int) -> Void

    var body: some View {
        Menu {
            Picker("Cycle to work on", selection: Binding(get: { current }, set: { if $0 != current { pick($0) } })) {
                ForEach(choices, id: \.self) { Text("Cycle \($0)").tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                if busy { ProgressView().controlSize(.small) }
                Text("Cycle \(current)").font(.lexend(14, .medium))
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(Brand.foreground)
            .padding(.horizontal, bordered ? 12 : 4)
            .frame(minHeight: bordered ? 36 : 44)
            .background(bordered ? Brand.raised : .clear, in: RoundedRectangle(cornerRadius: Brand.radius))
            .overlay(RoundedRectangle(cornerRadius: Brand.radius).strokeBorder(bordered ? Brand.line : .clear))
        }
        .disabled(busy)
        .accessibilityLabel("Cycle to work on: Cycle \(current)")
        .accessibilityHint("Switches which cycle My package shows")
    }
}

/// Adds the cycle switch to a stage page's toolbar: loads the student's choices, saves a pick
/// (the web's cycle cookie), then has the page load again on the new cycle.
private struct StudentCycleSwitch: ViewModifier {
    let reload: () async -> Void

    @Environment(\.portalClient) private var client
    @Environment(SessionStore.self) private var session
    @State private var gates: StudentGates?
    @State private var switching = false
    @State private var failed: Int?

    func body(content: Content) -> some View {
        content
            .toolbar {
                if let gates, let choices = gates.cycleChoices, choices.count > 1 {
                    ToolbarItem(placement: .primaryAction) {
                        CycleSwitchMenu(choices: choices, current: gates.cycleNumber, busy: switching, bordered: false) { cycle in
                            Task { await switchCycle(to: cycle) }
                        }
                    }
                }
            }
            .task { if gates == nil { await loadGates() } }
            .onReceive(NotificationCenter.default.publisher(for: StudentCycleChoice.changed)) { _ in
                Task { await loadGates() }
            }
            .alert("Couldn't switch cycles", isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Cycle \(failed ?? 0) isn't open to you right now.")
            }
    }

    private func loadGates() async {
        gates = try? await WorkAPI.resolve(client).gates()
    }

    private func switchCycle(to cycle: Int) async {
        guard !switching else { return }
        switching = true
        defer { switching = false }
        await StudentCycleChoice.choose(cycle, portal: client.portal)
        await loadGates()
        await reload()
        await session.load(using: client)
        if let shown = gates?.cycleNumber, shown != cycle { failed = cycle }
    }
}

extension View {
    /// The cycle switch in the toolbar of a student's stage page; `reload` loads the page again.
    func studentCycleSwitch(reload: @escaping () async -> Void) -> some View {
        modifier(StudentCycleSwitch(reload: reload))
    }
}
