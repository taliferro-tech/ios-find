//
//  SixteenAheadPreloader.swift
//  16Ahead "One tick ahead" preloader for iOS (SwiftUI, iOS 16+). Same file as
//  network-ios / pulse-ios; also compiled into the FindShare extension.
//
//  A wave of light sweeps clockwise around the 16-tick ring and the blue
//  tick always runs one step ahead of it. Two versions:
//    • Full screen:  .sixteenAheadLoading(isLoading)  or  SixteenAheadPreloader()
//    • On page:      SixteenAheadInlineLoader(), SixteenAheadMark(size: 20) in buttons,
//                    SixteenAheadSkeletonLine() for placeholder rows
//  Progress mode:  pass a SixteenAheadStep(current:total:) when the number of steps is known.
//  Honors Reduce Motion (the ring stops and shows the static mark).
//

import SwiftUI

// Note: stored properties are left non-private on purpose so the memberwise initializers
// stay usable from the rest of the app.

// MARK: - Tokens

enum SixteenAheadColors {
    static func ink(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(saHex: 0xF4F5F8) : Color(saHex: 0x111318)
    }
    static func blue(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(saHex: 0x5B8CFF) : Color(saHex: 0x2F6BFF)
    }
    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(saHex: 0x0E0F14) : Color(saHex: 0xF3F4F7)
    }
    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(saHex: 0x17181F) : .white
    }
    static func line(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(saHex: 0x262833) : Color(saHex: 0xE6E8EE)
    }
    static func sub(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(saHex: 0xA3A7B3) : Color(saHex: 0x5E6270)
    }
}

// Named saHex so it can't clash with Find's own Color(hex:) (AwardBadgeView), and so the
// share extension, which doesn't have that one, still compiles.
extension Color {
    init(saHex hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// Known progress, e.g. step 3 of 7 in a Mission.
struct SixteenAheadStep: Equatable {
    var current: Int
    var total: Int
    /// How many of the 16 ticks are lit.
    var litTicks: Int {
        guard total > 0 else { return 0 }
        let ratio = Double(min(max(current, 0), total)) / Double(total)
        return Int((ratio * 16).rounded())
    }
}

// MARK: - The mark

struct SixteenAheadMark: View {
    var size: CGFloat = 160
    /// nil = looping ("working"); non-nil = progress mode.
    var step: SixteenAheadStep? = nil
    var showNumber: Bool = true
    /// Override colors (e.g. white inside a blue button).
    var inkOverride: Color? = nil
    var leadOverride: Color? = nil

    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    private static let lap: Double = 1.6   // seconds per full sweep
    private static let dim: Double = 0.16  // resting tick opacity

    var body: some View {
        let animating = step == nil && !reduceMotion
        TimelineView(.animation(minimumInterval: nil, paused: !animating)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<16, id: \.self) { i in
                    tick(color: ink)
                        .opacity(opacity(for: i, at: t))
                        .rotationEffect(.degrees(Double(i) * 22.5))
                }
                tick(color: lead)
                    .shadow(color: lead.opacity(inkOverride == nil ? 0.55 : 0), radius: size * 0.05)
                    .rotationEffect(.degrees(Double(leadIndex(at: t)) * 22.5))
                    .animation(step == nil ? nil : .spring(response: 0.45, dampingFraction: 0.8),
                               value: step?.litTicks)
                if showNumber {
                    Text("16")
                        .font(.system(size: size * 0.27, weight: .heavy))
                        .kerning(-size * 0.01)
                        .foregroundStyle(ink)
                        .scaleEffect(animating ? breathe(at: t) : 1)
                }
            }
            .frame(width: size, height: size)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(step.map { "Step \($0.current) of \($0.total)" } ?? "Loading")
    }

    private var ink: Color { inkOverride ?? SixteenAheadColors.ink(scheme) }
    private var lead: Color { leadOverride ?? SixteenAheadColors.blue(scheme) }

    /// One tick: a capsule pushed out to the ring. Rotation happens around the mark's center.
    private func tick(color: Color) -> some View {
        Capsule()
            .fill(color)
            .frame(width: size * 0.075, height: size * 0.15)
            .offset(y: -size * 0.38)
    }

    private func phase(_ t: Double) -> Double {
        let x = t / Self.lap
        return x - floor(x)                // 0..<1
    }

    private func opacity(for i: Int, at t: Double) -> Double {
        if let step { return i < step.litTicks ? 1 : Self.dim }
        if reduceMotion { return 0.35 }
        // Each tick peaks when the wave passes it, then fades back over 55% of a lap.
        var p = phase(t) - Double(i) / 16
        p -= floor(p)
        return p < 0.55 ? 1 - (1 - Self.dim) * (p / 0.55) : Self.dim
    }

    private func leadIndex(at t: Double) -> Int {
        if let step { return step.litTicks % 16 }   // next tick after what's done
        if reduceMotion { return 1 }
        let head = Int(phase(t) * 16) % 16           // tick the wave is on now
        return (head + 1) % 16                       // blue runs one ahead
    }

    private func breathe(at t: Double) -> CGFloat {
        // 1.0 → 0.94 → 1.0 over two laps
        CGFloat(1 - 0.03 * (1 - cos(2 * .pi * t / (Self.lap * 2))))
    }
}

// MARK: - Full screen

struct SixteenAheadPreloader: View {
    /// Real current step text if you have it ("Drafting your follow-ups").
    /// When nil, generic lines rotate every 2 seconds.
    var status: String? = nil
    var step: SixteenAheadStep? = nil

    @Environment(\.colorScheme) var scheme

    private static let genericLines = [
        "Planning the steps…",
        "Handing work between apps…",
        "Checking the details…",
        "Almost there…"
    ]

    var body: some View {
        ZStack {
            SixteenAheadColors.background(scheme).ignoresSafeArea()
            VStack(spacing: 26) {
                SixteenAheadMark(size: 170, step: step)
                Text("16Ahead")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(SixteenAheadColors.ink(scheme))
                    .padding(.top, -6)
                if let step {
                    Text("STEP \(step.current) OF \(step.total)")
                        .font(.system(size: 13, weight: .bold))
                        .kerning(1.6)
                        .foregroundStyle(SixteenAheadColors.blue(scheme))
                }
                statusView
                    .frame(height: 26)
                    .clipped()
            }
            .padding(32)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var statusView: some View {
        if let status {
            Text(status).statusStyle(scheme)
        } else {
            TimelineView(.periodic(from: .now, by: 2)) { context in
                let index = Int(context.date.timeIntervalSinceReferenceDate / 2) % Self.genericLines.count
                Text(Self.genericLines[index])
                    .statusStyle(scheme)
                    .id(index)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                            removal: .move(edge: .top).combined(with: .opacity)))
                    .animation(.easeInOut(duration: 0.35), value: index)
            }
        }
    }
}

private extension Text {
    func statusStyle(_ scheme: ColorScheme) -> some View {
        self.font(.system(size: 17))
            .foregroundStyle(SixteenAheadColors.sub(scheme))
            .multilineTextAlignment(.center)
    }
}

/// Shows the full-screen preloader over any view.
/// Waits 0.3s before appearing (so quick loads don't flash) and stays at least 0.6s once shown.
struct SixteenAheadLoadingModifier: ViewModifier {
    var isLoading: Bool
    var status: String?
    var step: SixteenAheadStep?

    @State private var visible = false
    @State private var shownAt: Date? = nil

    func body(content: Content) -> some View {
        content
            .overlay {
                if visible {
                    SixteenAheadPreloader(status: status, step: step)
                        .transition(.opacity)
                }
            }
            .task(id: isLoading) {
                if isLoading {
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.25)) { visible = true }
                    shownAt = Date()
                } else if visible {
                    let elapsed = Date().timeIntervalSince(shownAt ?? .distantPast)
                    if elapsed < 0.6 {
                        try? await Task.sleep(nanoseconds: UInt64((0.6 - elapsed) * 1_000_000_000))
                    }
                    withAnimation(.easeOut(duration: 0.4)) { visible = false }
                }
            }
    }
}

extension View {
    /// `.sixteenAheadLoading(viewModel.isWorking, status: viewModel.currentStep)`
    func sixteenAheadLoading(_ isLoading: Bool,
                             status: String? = nil,
                             step: SixteenAheadStep? = nil) -> some View {
        modifier(SixteenAheadLoadingModifier(isLoading: isLoading, status: status, step: step))
    }
}

// MARK: - On page

struct SixteenAheadInlineLoader: View {
    var title: String = "Working on it…"
    var detail: String? = nil
    var step: SixteenAheadStep? = nil

    @Environment(\.colorScheme) var scheme

    var body: some View {
        HStack(spacing: 14) {
            SixteenAheadMark(size: 44, step: step)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(SixteenAheadColors.ink(scheme))
                if let detail {
                    Text(detail)
                        .font(.system(size: 14))
                        .foregroundStyle(SixteenAheadColors.sub(scheme))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(SixteenAheadColors.card(scheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(SixteenAheadColors.line(scheme), lineWidth: 1)
        )
    }
}

/// Use inside a primary button: Label { Text("Saving…") } icon: { SixteenAheadButtonSpinner() }
struct SixteenAheadButtonSpinner: View {
    var body: some View {
        SixteenAheadMark(size: 20, showNumber: false, inkOverride: .white, leadOverride: .white)
    }
}

/// Shimmering placeholder line for content that's still loading.
struct SixteenAheadSkeletonLine: View {
    var widthFraction: CGFloat = 1
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: reduceMotion)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let x = CGFloat((t / 1.4).truncatingRemainder(dividingBy: 1))
                let base = SixteenAheadColors.line(scheme)
                let hi = SixteenAheadColors.card(scheme).opacity(0.7)
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(base)
                    .overlay(
                        LinearGradient(colors: [base, hi, base], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.6)
                            .offset(x: reduceMotion ? 0 : (x * 1.6 - 0.6) * geo.size.width * widthFraction)
                            .opacity(reduceMotion ? 0 : 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .frame(width: geo.size.width * widthFraction, alignment: .leading)
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

// MARK: - Previews

struct SixteenAheadPreloader_Previews: PreviewProvider {
    struct Demo: View {
        @State private var step = SixteenAheadStep(current: 3, total: 7)
        var body: some View {
            ScrollView {
                VStack(spacing: 20) {
                    SixteenAheadInlineLoader(detail: "Drafting your follow-ups")
                    SixteenAheadInlineLoader(title: "Running your Mission", detail: "Step 3 of 7", step: step)
                    VStack(alignment: .leading, spacing: 12) {
                        SixteenAheadSkeletonLine(widthFraction: 0.6)
                        SixteenAheadSkeletonLine()
                        SixteenAheadSkeletonLine(widthFraction: 0.85)
                    }
                    .padding(20)
                    Button {} label: {
                        Label { Text("Saving…").bold() } icon: { SixteenAheadButtonSpinner() }
                            .padding(.horizontal, 22).frame(height: 48)
                            .background(Capsule().fill(Color(saHex: 0x2F6BFF)))
                            .foregroundStyle(.white)
                    }
                }
                .padding(24)
            }
        }
    }

    static var previews: some View {
        Group {
            SixteenAheadPreloader().previewDisplayName("Full screen · light")
            SixteenAheadPreloader().preferredColorScheme(.dark).previewDisplayName("Full screen · dark")
            SixteenAheadPreloader(status: "Drafting your follow-ups", step: SixteenAheadStep(current: 3, total: 7))
                .previewDisplayName("Full screen · progress")
            Demo().previewDisplayName("On page · light")
            Demo().preferredColorScheme(.dark).previewDisplayName("On page · dark")
        }
    }
}

// MARK: - Screenshot demo (DEBUG only)

/// `-preloaderDemo full` shows the full-screen preloader, `-preloaderDemo inline`
/// the on-page loader, button spinner and skeleton lines. Debug builds only.
enum SixteenAheadPreloaderDemo {
    static var mode: String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-preloaderDemo"), i + 1 < args.count else { return nil }
        return args[i + 1]
        #else
        return nil
        #endif
    }

    struct Screen: View {
        let mode: String
        let status: String
        let detail: String
        @Environment(\.colorScheme) var scheme

        var body: some View {
            if mode == "full" {
                SixteenAheadPreloader(status: status)
            } else {
                ZStack {
                    SixteenAheadColors.background(scheme).ignoresSafeArea()
                    VStack(alignment: .leading, spacing: 20) {
                        SixteenAheadInlineLoader(detail: detail)
                        VStack(alignment: .leading, spacing: 12) {
                            SixteenAheadSkeletonLine(widthFraction: 0.6)
                            SixteenAheadSkeletonLine()
                            SixteenAheadSkeletonLine(widthFraction: 0.85)
                        }
                        .padding(20)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(SixteenAheadColors.card(scheme)))
                        Label { Text("Saving…").bold() } icon: { SixteenAheadButtonSpinner() }
                            .padding(.horizontal, 22).frame(height: 48)
                            .background(Capsule().fill(Color(saHex: 0x2F6BFF)))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .padding(24)
                }
            }
        }
    }
}
