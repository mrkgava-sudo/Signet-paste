import SwiftUI
import UniformTypeIdentifiers
import UIKit
import Security

enum SignetStyle {
    static let background = Color(hex: 0x0B1016)
    static let surface = Color(hex: 0x131B24)
    static let surface2 = Color(hex: 0x1A2530)
    static let line = Color(hex: 0x293744)
    static let text = Color(hex: 0xF1F5F7)
    static let muted = Color(hex: 0x8B9AA7)
    static let purple = Color(hex: 0x63E6BE)
    static let pink = Color(hex: 0x63E6BE)
    static let green = Color(hex: 0x63E6BE)
    static let amber = Color(hex: 0xF5B85B)
}
extension Color {
    init(hex: UInt) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
}
let signetGradient = SignetStyle.purple


extension View {
    @ViewBuilder
    func signetGlass(cornerRadius: CGFloat = 18) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius))
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
        }
        #else
        self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
        #endif
    }
}



private struct SignetPressStyle: ButtonStyle {
    @AppStorage("signet.animationSpeed") private var animationSpeed = 1.0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.3 / animationSpeed, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

struct SignetView: View {
    @State private var tab = 1
    @State private var showSettings = false

    private let tabs: [(title: String, icon: String)] = [
        ("Каталог", "square.grid.2x2"),
        ("Подпись", "signature"),
        ("Ключи", "key.horizontal"),
        ("Файлы", "folder")
    ]

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack {
                SignetStyle.background
                Group {
                    switch tab {
                    case 0: Sources()
                    case 1: SignerScreen()
                    case 2: Certs()
                    default: FileManagerScreen()
                    }
                }
                .id(tab)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            bottomNavigation
        }
        .background(SignetStyle.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) {
            SettingsPanel()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .preferredColorScheme(.dark)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(SignetStyle.purple)
                    .frame(width: 38, height: 38)
                Image(systemName: "signature")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color(hex: 0x07130F))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("SIGNET")
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .tracking(2.2)
                    .foregroundStyle(SignetStyle.text)
                Text("LOCAL IPA WORKSPACE")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(SignetStyle.muted)
            }
            Spacer()
            HStack(spacing: 5) {
                Circle().fill(SignetStyle.green).frame(width: 6, height: 6)
                Text("ON DEVICE")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(0.5)
                    .foregroundStyle(SignetStyle.green)
            }
            .padding(.horizontal, 9).padding(.vertical, 7)
            .background(SignetStyle.green.opacity(0.09), in: Capsule())
            Button { showSettings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(SignetStyle.text)
                    .frame(width: 36, height: 36)
                    .background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 11))
            }
            .accessibilityLabel("Настройки")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(SignetStyle.background)
        .overlay(alignment: .bottom) {
            Rectangle().fill(SignetStyle.line).frame(height: 1)
        }
    }

    private var bottomNavigation: some View {
        HStack(spacing: 5) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { index, item in
                Button {
                    guard tab != index else { return }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                        tab = index
                    }
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: item.icon)
                            .font(.system(size: 16, weight: .semibold))
                        Text(item.title)
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(tab == index ? SignetStyle.purple : SignetStyle.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if tab == index {
                            RoundedRectangle(cornerRadius: 13)
                                .fill(SignetStyle.purple.opacity(0.11))
                                .overlay(alignment: .top) {
                                    Capsule().fill(SignetStyle.purple).frame(width: 20, height: 2)
                                }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 5)
        .background(SignetStyle.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(SignetStyle.line).frame(height: 1)
        }
    }
}

private struct SettingsPanel: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("signet.animationSpeed") private var animationSpeed = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Настройки")
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(SignetStyle.text)
                    Text("Параметры Signet")
                        .font(.system(size: 12))
                        .foregroundStyle(SignetStyle.muted)
                }
                Spacer()
                Button("Готово") { dismiss() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SignetStyle.purple)
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Скорость анимаций")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(SignetStyle.text)
                    Spacer()
                    Text(String(format: "%.1f×", animationSpeed))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(SignetStyle.purple)
                }
                Slider(value: $animationSpeed, in: 0.3...2.0, step: 0.1)
                    .tint(SignetStyle.purple)
            }
            .padding(16)
            .background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 16))
            settingsLine("Обработка файлов", value: "Локально")
            settingsLine("Приватный ключ", value: "Остаётся на устройстве")
            settingsLine("Минимальная iOS", value: "iOS 16")
            Spacer()
            Text("Подпись требует совместимых сертификата, provisioning profile и исходного IPA.")
                .font(.system(size: 11))
                .foregroundStyle(SignetStyle.muted)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SignetStyle.background.ignoresSafeArea())
    }

    private func settingsLine(_ title: String, value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(SignetStyle.muted)
            Spacer()
            Text(value).foregroundStyle(SignetStyle.text)
        }
        .font(.system(size: 12, weight: .medium))
        .padding(14)
        .background(SignetStyle.surface, in: RoundedRectangle(cornerRadius: 13))
    }
}

