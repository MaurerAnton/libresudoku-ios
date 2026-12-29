// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import LibreSudokuCore

public struct LearnView: View {
    @Environment(\.appTheme) private var theme
    @State private var selectedTab = 0

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            Picker("Learn", selection: $selectedTab) {
                Text("Sudoku").tag(0)
                Text("App").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            if selectedTab == 0 {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(TutorialLesson.allCases) { lesson in
                            NavigationLink {
                                TutorialPlayerView(lesson: lesson)
                            } label: {
                                HStack {
                                    Image(systemName: "book.fill")
                                        .foregroundColor(theme.scheme.primary)
                                    Text(lesson.rawValue)
                                        .font(.body.weight(.semibold))
                                        .foregroundColor(theme.scheme.onSurface)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundColor(theme.scheme.onSurfaceVariant)
                                }
                                .padding(14)
                                .background(theme.scheme.surfaceVariant)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Toolbar")
                            .font(.headline)
                            .foregroundColor(theme.scheme.primary)
                        Text("A panel under the keyboard")
                            .font(.subheadline)
                            .foregroundColor(theme.scheme.onSurface)
                        Text("You can press and hold the Notes button to open the Notes menu, where you can clear or compute notes and toggle their visibility")
                            .font(.subheadline)
                            .foregroundColor(theme.scheme.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(theme.scheme.surfaceVariant)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(16)
                }
            }
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle("Learn")
    }
}

public struct TutorialPlayerView: View {
    public let lesson: TutorialLesson
    @Environment(\.appTheme) private var theme
    @State private var pageIndex: Int = 0

    public init(lesson: TutorialLesson) {
        self.lesson = lesson
    }

    public var body: some View {
        let pages = lesson.pages
        let safeIndex = min(max(0, pageIndex), max(0, pages.count - 1))
        VStack(spacing: 12) {
            if !pages.isEmpty {
                let page = pages[safeIndex]
                SudokuBoardView(
                    board: page.boardCells,
                    gameType: .default9x9,
                    notes: page.notes,
                    settings: GameSettings(),
                    theme: theme,
                    hintBoard: BoardHint(
                        region: page.region,
                        support: page.support,
                        focus: page.focus,
                        mistake: page.mistake.first
                    ),
                    locked: true
                )
                .padding(.horizontal, 16)

                ScrollView {
                    Text(page.text)
                        .font(.body)
                        .foregroundColor(theme.scheme.onSurface)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(theme.scheme.surfaceVariant)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal, 16)
                }
                .frame(maxHeight: 140)

                HStack {
                    Button("Previous") {
                        if pageIndex > 0 { pageIndex -= 1 }
                    }
                    .disabled(pageIndex == 0)
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("tutorial_prev_button")

                    Spacer()
                    Text("\(safeIndex + 1) / \(pages.count)")
                        .font(.caption)
                        .foregroundColor(theme.scheme.onSurfaceVariant)

                    Spacer()
                    Button("Next") {
                        if pageIndex + 1 < pages.count { pageIndex += 1 }
                    }
                    .disabled(pageIndex + 1 >= pages.count)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("tutorial_next_button")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
        }
        .background(theme.scheme.background.ignoresSafeArea())
        .navigationTitle(lesson.rawValue)
    }
}
