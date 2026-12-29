import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Palette & theme

extension Color {
    init(hex: UInt) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255,
            opacity: 1
        )
    }
}

/// The new Signet instrument-panel palette. Colours are derived from the
/// selected accent so every screen reacts to the appearance settings.
enum SignetTheme {
    static var appearance: SignetAppearance { SignetAppearance.shared }
    static var palette: AccentPalette { appearance.palette }

    static var accent: Color { palette.primary }
    static var accent2: Color { palette.secondary }

    static let ink = Color(hex: 0x06070C)
    static let inkDeep = Color(hex: 0x040509)
    static var canvas: Color { appearance.backgroundStyle == .minimal ? inkDeep : ink }

    static let panelDark = Color(hex: 0x0A0C12)
    static let panelLift = Color(hex: 0x10131C)
    static var panelFill: Color { appearance.cardStyle == .glass ? panelLift : panelDark }

    static let raised = Color(hex: 0x171B27)
    static let inset = Color(hex: 0x07090E)

    static let text = Color(hex: 0xF3F5FA)
    static let muted = Color(hex: 0x8B93A7)
    static let faint = Color(hex: 0x565D70)

    static let green = Color(hex: 0x39DF8B)
    static let amber = Color(hex: 0xFFB247)
    static let warning = Color(hex: 0xFF6156)
    static let red = warning

    static let line = Color.white.opacity(0.075)
    static let lineStrong = Color.white.opacity(0.15)

    static var corner: CGFloat { CGFloat(appearance.cornerRadius) }
    static var cornerSmall: CGFloat { max(10, CGFloat(appearance.cornerRadius) - 10) }
    static var glow: Bool { appearance.glowEnabled }

    static var accentSoft: Color { accent.opacity(0.14) }
    static var accentBorder: Color { accent.opacity(0.34) }
}

extension Font {
    static func signetDisplay(_ size: CGFloat, weight: Font.Weight = .black) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func signetMono(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func signetBody(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension UTType {
    static let ipaArchive = UTType(filenameExtension: "ipa") ?? .archive
    static let pkcs12Bundle = UTType(filenameExtension: "p12") ?? .data
    static let provisioningProfile = UTType(filenameExtension: "mobileprovision") ?? .data
    static let dylibLibrary = UTType(filenameExtension: "dylib") ?? .data
    static let debArchive = UTType(filenameExtension: "deb") ?? .data
}

// MARK: - Backdrop

struct SignetBackdrop: View {
    var body: some View {
        ZStack {
            SignetTheme.canvas
            switch SignetTheme.appearance.backgroundStyle {
            case .aurora:
                SignetAuroraBackdrop()
            case .grid:
                SignetGridBackdrop()
            case .minimal:
                EmptyView()
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

private struct SignetAuroraBackdrop: View {
    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let accent = SignetTheme.accent
            let accent2 = SignetTheme.accent2
            let radius = max(size.width, size.height)

            context.fill(
                Path(rect),
                with: .radialGradient(
                    Gradient(colors: [accent.opacity(0.30), accent.opacity(0.09), accent.opacity(0.0)]),
                    center: CGPoint(x: size.width * 0.96, y: size.height * 0.02),
                    startRadius: 0,
                    endRadius: radius * 0.62
                )
            )
            context.fill(
                Path(rect),
                with: .radialGradient(
                    Gradient(colors: [accent2.opacity(0.11), accent2.opacity(0.0)]),
                    center: CGPoint(x: -size.width * 0.08, y: size.height * 0.78),
                    startRadius: 0,
                    endRadius: radius * 0.48
                )
            )
            context.fill(
                Path(rect),
                with: .radialGradient(
                    Gradient(colors: [Color.clear, Color.black.opacity(0.42)]),
                    center: CGPoint(x: size.width * 0.5, y: size.height * 0.36),
                    startRadius: size.height * 0.22,
                    endRadius: radius * 0.9
                )
            )
        }
        .ignoresSafeArea()
    }
}

private struct SignetGridBackdrop: View {
    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let accent = SignetTheme.accent
            context.fill(
                Path(rect),
                with: .radialGradient(
                    Gradient(colors: [accent.opacity(0.16), accent.opacity(0.02), Color.clear]),
                    center: CGPoint(x: size.width * 0.86, y: 0),
                    startRadius: 0,
                    endRadius: max(size.width, size.height) * 0.7
                )
            )
            var lines = Path()
            let step: CGFloat = 30
            var x: CGFloat = step
            while x < size.width {
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
                x += step
            }
            var y: CGFloat = step
            while y < size.height {
                lines.move(to: CGPoint(x: 0, y: y))
                lines.addLine(to: CGPoint(x: size.width, y: y))
                y += step
            }
            context.stroke(lines, with: .color(Color.white.opacity(0.032)), lineWidth: 0.6)

            var crosses = Path()
            var gx: CGFloat = step
            while gx < size.width {
                var gy: CGFloat = step
                while gy < size.height {
                    crosses.move(to: CGPoint(x: gx - 2.5, y: gy))
                    crosses.addLine(to: CGPoint(x: gx + 2.5, y: gy))
                    crosses.move(to: CGPoint(x: gx, y: gy - 2.5))
                    crosses.addLine(to: CGPoint(x: gx, y: gy + 2.5))
                    gy += step * 2
                }
                gx += step * 2
            }
            context.stroke(crosses, with: .color(accent.opacity(0.16)), lineWidth: 0.7)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Screen scaffold

struct SignetScreen<Content: View>: View {
    var bottomInset: CGFloat = 124
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                content()
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, bottomInset)
        }
        .scrollIndicators(.hidden)
        .background(SignetBackdrop())
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - Brand mark & masthead

struct SignetMark: View {
    var tint: Color = SignetTheme.accent
    var size: CGFloat = 14

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                .strokeBorder(tint, lineWidth: 1.5)
                .frame(width: size * 0.82, height: size * 0.82)
                .rotationEffect(.degrees(45))
            Circle()
                .fill(tint)
                .frame(width: size * 0.26, height: size * 0.26)
        }
        .frame(width: size, height: size)
    }
}

struct SignetMasthead<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var eyebrow: String = "SIGNET"
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 8) {
                    SignetMark()
                    Text(eyebrow.uppercased())
                        .font(.signetMono(10, weight: .bold))
                        .tracking(2.4)
                        .foregroundStyle(SignetTheme.accent)
                }
                Spacer(minLength: 8)
                HStack(spacing: 10) { trailing() }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.signetDisplay(34))
                    .foregroundStyle(SignetTheme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.signetMono(11, weight: .medium))
                        .foregroundStyle(SignetTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Rectangle()
                .fill(SignetTheme.line)
                .frame(height: 1)
        }
        .padding(.top, 2)
    }
}

extension SignetMasthead where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, eyebrow: String = "SIGNET") {
        self.init(title: title, subtitle: subtitle, eyebrow: eyebrow) { EmptyView() }
    }
}

// MARK: - Panels

struct SignetPanel<Content: View>: View {
    var padding: CGFloat = 16
    var tone: Color? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous)
                    .fill(SignetTheme.panelFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(SignetTheme.appearance.cardStyle == .glass ? 0.05 : 0.02),
                                        Color.clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .init(x: 0.5, y: 0.42)
                                )
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous)
                    .strokeBorder(tone?.opacity(0.5) ?? SignetTheme.line, lineWidth: 0.8)
            )
    }
}

struct SignetPanelTitle: View {
    var index: String? = nil
    let title: String
    var trailing: String? = nil
    var tint: Color = SignetTheme.accent

    var body: some View {
        HStack(spacing: 8) {
            if let index {
                Text(index)
                    .font(.signetDisplay(15, weight: .bold))
                    .foregroundStyle(tint)
            }
            Text(title.uppercased())
                .font(.signetMono(10, weight: .bold))
                .tracking(1.5)
                .foregroundStyle(SignetTheme.muted)
                .lineLimit(1)
            Rectangle()
                .fill(SignetTheme.line)
                .frame(height: 1)
            if let trailing, !trailing.isEmpty {
                Text(trailing.uppercased())
                    .font(.signetMono(9.5, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(tint)
                    .lineLimit(1)
            }
        }
    }
}

struct SignetDivider: View {
    var body: some View {
        Rectangle()
            .fill(SignetTheme.line)
            .frame(height: 0.7)
    }
}

struct SignetGlyph: View {
    let symbol: String
    var tint: Color = SignetTheme.accent
    var size: CGFloat = 38
    var solid: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.31, style: .continuous)
                .fill(solid ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.13)))
            if !solid {
                RoundedRectangle(cornerRadius: size * 0.31, style: .continuous)
                    .strokeBorder(tint.opacity(0.3), lineWidth: 0.8)
            }
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(solid ? Color.white : tint)
        }
        .frame(width: size, height: size)
    }
}

struct SignetTag: View {
    let text: String
    var tint: Color = SignetTheme.accent

    var body: some View {
        Text(text.uppercased())
            .font(.signetMono(9, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(tint.opacity(0.28), lineWidth: 0.7)
            )
    }
}

struct SignetNotice: View {
    var icon: String = "info.circle.fill"
    var tint: Color = SignetTheme.muted
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .font(.signetBody(12.5))
                .foregroundStyle(tint == SignetTheme.muted ? SignetTheme.muted : tint)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(tint.opacity(0.07), in: RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous)
                .strokeBorder(tint.opacity(0.2), lineWidth: 0.7)
        )
    }
}

// MARK: - Buttons

struct SignetPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct SignetPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.signetBody(15, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: min(SignetTheme.corner, 18), style: .continuous)
                    .fill(SignetTheme.accent)
            )
            .overlay(
                RoundedRectangle(cornerRadius: min(SignetTheme.corner, 18), style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.28), Color.clear],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
            )
            .shadow(color: SignetTheme.glow ? SignetTheme.accent.opacity(0.32) : .clear, radius: 14, x: 0, y: 6)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct SignetSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.signetBody(14, weight: .semibold))
            .foregroundStyle(SignetTheme.text)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(SignetTheme.raised, in: RoundedRectangle(cornerRadius: min(SignetTheme.corner, 16), style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: min(SignetTheme.corner, 16), style: .continuous)
                    .strokeBorder(SignetTheme.line, lineWidth: 0.8)
            )
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct SignetChipButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.signetBody(12, weight: .semibold))
            .foregroundStyle(SignetTheme.text)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(SignetTheme.raised, in: Capsule())
            .overlay(Capsule().strokeBorder(SignetTheme.line, lineWidth: 0.8))
            .opacity(configuration.isPressed ? 0.66 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct SignetIconButton: View {
    let symbol: String
    var tint: Color = SignetTheme.text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(SignetTheme.raised, in: Circle())
                .overlay(Circle().strokeBorder(SignetTheme.line, lineWidth: 0.8))
        }
        .buttonStyle(SignetPressStyle())
    }
}

// MARK: - Inputs

struct SignetInput: View {
    let placeholder: String
    @Binding var text: String
    var mono: Bool = false
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 9) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SignetTheme.faint)
            }
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(mono ? .signetMono(12.5, weight: .medium) : .signetBody(14, weight: .medium))
                .foregroundStyle(SignetTheme.text)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(SignetTheme.inset, in: RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous)
                .strokeBorder(SignetTheme.line, lineWidth: 0.8)
        )
    }
}

struct SignetSecretInput: View {
    let placeholder: String
    @Binding var text: String
    var icon: String? = "key.fill"
    @State private var reveal = false

    var body: some View {
        HStack(spacing: 9) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SignetTheme.amber)
            }
            Group {
                if reveal {
                    TextField(placeholder, text: $text)
                } else {
                    SecureField(placeholder, text: $text)
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.signetMono(12.5, weight: .medium))
            .foregroundStyle(SignetTheme.text)
            Button {
                reveal.toggle()
            } label: {
                Image(systemName: reveal ? "eye.slash" : "eye")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SignetTheme.muted)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(SignetTheme.inset, in: RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous)
                .strokeBorder(SignetTheme.line, lineWidth: 0.8)
        )
    }
}

struct SignetToggleRow: View {
    let title: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.signetBody(13.5, weight: .semibold))
                    .foregroundStyle(SignetTheme.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.signetBody(11.5))
                        .foregroundStyle(SignetTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(SignetTheme.accent)
        .padding(.vertical, 2)
    }
}

struct SignetSelector<Value: Hashable>: View {
    struct Item: Identifiable {
        let value: Value
        let title: String
        var icon: String? = nil
        var id: Value { value }
    }

    let items: [Item]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let active = item.value == selection
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
                        selection = item.value
                    }
                } label: {
                    HStack(spacing: 5) {
                        if let icon = item.icon {
                            Image(systemName: icon)
                                .font(.system(size: 11, weight: .bold))
                        }
                        Text(item.title)
                            .font(.signetBody(12, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(active ? Color.white : SignetTheme.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(SignetTheme.accent)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(SignetTheme.inset, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(SignetTheme.line, lineWidth: 0.8))
    }
}

struct SignetFileSlot: View {
    let icon: String
    var tint: Color = SignetTheme.accent
    let title: String
    let subtitle: String
    let ready: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                SignetGlyph(symbol: icon, tint: tint, size: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.signetBody(13.5, weight: .semibold))
                        .foregroundStyle(SignetTheme.text)
                    Text(subtitle)
                        .font(.signetMono(10.5, weight: .medium))
                        .foregroundStyle(SignetTheme.muted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: ready ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(ready ? SignetTheme.green : SignetTheme.faint)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SignetPressStyle())
    }
}

struct SignetFileRail: View {
    let files: [URL]
    let onPick: (URL) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(files, id: \.path) { url in
                    Button {
                        onPick(url)
                    } label: {
                        Text(url.lastPathComponent)
                            .font(.signetMono(10, weight: .medium))
                            .foregroundStyle(SignetTheme.text)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(SignetTheme.inset, in: Capsule())
                            .overlay(Capsule().strokeBorder(SignetTheme.line, lineWidth: 0.7))
                    }
                    .buttonStyle(SignetPressStyle())
                }
            }
            .padding(.vertical, 1)
        }
    }
}

// MARK: - Document picker

struct SignetDocumentPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let allowedContentTypes: [UTType]
    let allowsMultipleSelection: Bool
    let onPick: ([URL]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> PickerPresenterController {
        let controller = PickerPresenterController()
        controller.view.backgroundColor = .clear
        return controller
    }

    func updateUIViewController(_ controller: PickerPresenterController, context: Context) {
        context.coordinator.parent = self
        context.coordinator.presenter = controller
        guard isPresented, !controller.isPickerPresented else { return }
        controller.isPickerPresented = true
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: allowedContentTypes, asCopy: true)
        picker.allowsMultipleSelection = allowsMultipleSelection
        picker.delegate = context.coordinator
        DispatchQueue.main.async { controller.presentDocumentPicker(picker) }
    }

    static func dismantleUIViewController(_ controller: PickerPresenterController, coordinator: Coordinator) {
        controller.dismiss(animated: false)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var parent: SignetDocumentPicker
        weak var presenter: PickerPresenterController?

        init(parent: SignetDocumentPicker) { self.parent = parent }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            presenter?.isPickerPresented = false
            parent.isPresented = false
            parent.onPick(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            presenter?.isPickerPresented = false
            parent.isPresented = false
            parent.onPick([])
        }
    }
}

final class PickerPresenterController: UIViewController {
    var isPickerPresented = false
    private var pendingPicker: UIDocumentPickerViewController?

    func presentDocumentPicker(_ picker: UIDocumentPickerViewController) {
        pendingPicker = picker
        showPendingPickerIfPossible()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        showPendingPickerIfPossible()
    }

    private func showPendingPickerIfPossible() {
        guard let picker = pendingPicker, view.window != nil, presentedViewController == nil else { return }
        pendingPicker = nil
        present(picker, animated: true)
    }
}
