// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import LibreSudokuCore

public struct WelcomeOnboardingView: View {
    @EnvironmentObject var settingsVM: SettingsViewModel
    @Environment(\.appTheme) private var theme
    @State private var page = 0

    public var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "square.grid.3x3.fill")
                .font(.system(size: 54))
                .foregroundColor(theme.scheme.primary)

            Text("Welcome")
                .font(.largeTitle.weight(.bold))
                .foregroundColor(theme.scheme.onSurface)

            if page == 0 {
                VStack(spacing: 12) {
                    SampleMiniBoardPreview(theme: theme)
                        .frame(width: 190, height: 190)
                    Text("A classic sudoku looks as follows")
                        .font(.headline)
                        .foregroundColor(theme.scheme.onSurface)
                    Text("The goal is to fill all cells with numbers from 1 to 9, ensuring that values do not repeat in any column, row, or 3x3 box.")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundColor(theme.scheme.onSurfaceVariant)
                        .padding(.horizontal, 24)
                }
            } else {
                VStack(spacing: 14) {
                    Text("We recommend checking the settings to customize the app to your liking.")
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .foregroundColor(theme.scheme.onSurface)
                        .padding(.horizontal, 24)
                    Text("Do you already have a backup? Restore it now")
                        .font(.subheadline)
                        .foregroundColor(theme.scheme.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
            }

            Spacer()

            HStack(spacing: 14) {
                if page > 0 {
                    Button("Back") { page -= 1 }
                        .buttonStyle(.bordered)
                }
                Button(page == 0 ? "Next" : "Start") {
                    if page == 0 {
                        page = 1
                    } else {
                        settingsVM.settingsStore.firstLaunch = false
                        settingsVM.notifyChanged()
                    }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("onboarding_next_button")
            }
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.scheme.background.ignoresSafeArea())
    }
}

public struct SampleMiniBoardPreview: View {
    let theme: AppThemeColors
    private let sample: [[Int]] = [
        [5, 3, 0, 0, 7, 0, 0, 0, 0],
        [6, 0, 0, 1, 9, 5, 0, 0, 0],
        [0, 9, 8, 0, 0, 0, 0, 6, 0],
        [8, 0, 0, 0, 6, 0, 0, 0, 3],
        [4, 0, 0, 8, 0, 3, 0, 0, 1],
        [7, 0, 0, 0, 2, 0, 0, 0, 6],
        [0, 6, 0, 0, 0, 0, 2, 8, 0],
        [0, 0, 0, 4, 1, 9, 0, 0, 5],
        [0, 0, 0, 0, 8, 0, 0, 7, 9],
    ]

    public var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / 9.0
            Canvas { context, _ in
                context.fill(Path(CGRect(x: 0, y: 0, width: side, height: side)), with: .color(theme.scheme.surface))
                for r in 0..<9 {
                    for c in 0..<9 {
                        let v = sample[r][c]
                        if v != 0 {
                            let rect = CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell, height: cell)
                            let text = Text("\(v)")
                                .font(.system(size: cell * 0.6, weight: .semibold, design: .rounded))
                                .foregroundColor(theme.scheme.primary)
                            context.draw(text, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
                        }
                    }
                }
                for i in 0...9 {
                    let pos = CGFloat(i) * cell
                    let isSection = i % 3 == 0 || i == 9
                    var hPath = Path()
                    hPath.move(to: CGPoint(x: 0, y: pos))
                    hPath.addLine(to: CGPoint(x: side, y: pos))
                    context.stroke(hPath, with: .color(isSection ? theme.thickLineColor : theme.thinLineColor), lineWidth: isSection ? 1.8 : 0.7)

                    var vPath = Path()
                    vPath.move(to: CGPoint(x: pos, y: 0))
                    vPath.addLine(to: CGPoint(x: pos, y: side))
                    context.stroke(vPath, with: .color(isSection ? theme.thickLineColor : theme.thinLineColor), lineWidth: isSection ? 1.8 : 0.7)
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}

public struct SettingsLanguageInfoView: View {
    @Environment(\.appTheme) private var theme
    @State private var selectedTag = ""

    private let supportedLanguages: [(tag: String, name: String)] = [
        ("", "Default (English)"),
        ("ar", "Arabic"),
        ("de", "German"),
        ("es", "Spanish"),
        ("fr", "French"),
        ("hi", "Hindi"),
        ("it", "Italian"),
        ("ja", "Japanese"),
        ("pl", "Polish"),
        ("pt-rBR", "Portuguese (Brazil)"),
        ("zh-rCN", "Chinese (Simplified)"),
    ]

    public var body: some View {
        List {
            Section {
                ForEach(supportedLanguages, id: \.tag) { lang in
                    Button {
                        selectedTag = lang.tag
                    } label: {
                        HStack {
                            Text(lang.name).foregroundColor(theme.scheme.onSurface)
                            Spacer()
                            if selectedTag == lang.tag {
                                Image(systemName: "checkmark").foregroundColor(theme.scheme.primary)
                            }
                        }
                    }
                }
            } footer: {
                Text("This native iOS port includes complete English UI strings.")
            }
        }
        .navigationTitle("App language")
    }
}
