// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UIKit
import LibreSudokuCore

@main
struct LibreSudokuApp: App {
    @StateObject private var settingsVM: SettingsViewModel
    @StateObject private var homeVM: HomeViewModel
    @StateObject private var statsVM: StatisticsViewModel
    @Environment(\.scenePhase) private var scenePhase

    private let database: AppDatabase

    init() {
        let db: AppDatabase
        if ProcessInfo.processInfo.arguments.contains("-ui-testing-reset") {
            let tmpPath = NSTemporaryDirectory() + "libresudoku-uitest.sqlite"
            try? FileManager.default.removeItem(atPath: tmpPath)
            db = (try? AppDatabase(path: tmpPath)) ?? (try! AppDatabase.inMemory())
        } else {
            db = (try? AppDatabase()) ?? (try! AppDatabase.inMemory())
        }
        let settings = SettingsStore()
        let theme = ThemeSettingsStore()
        let tips = TipCardsStore()

        if ProcessInfo.processInfo.arguments.contains("-ui-testing-reset") {
            settings.firstLaunch = false
            settings.firstGame = false
            settings.timerEnabled = true
            settings.dateFormat = ""
            theme.darkTheme = 0
            theme.amoledBlack = false
            theme.monetSudokuBoard = true
            theme.boardCrossHighlight = false
            theme.themeColorSeed = EnumConstants.defaultThemeSeedColor
            theme.themePaletteStyle = 0
            theme.isUserDefinedSeedColor = false
        }

        self.database = db
        _settingsVM = StateObject(wrappedValue: SettingsViewModel(
            database: db,
            settingsStore: settings,
            themeStore: theme,
            tipCardsStore: tips
        ))
        _homeVM = StateObject(wrappedValue: HomeViewModel(database: db, settingsStore: settings))
        _statsVM = StateObject(wrappedValue: StatisticsViewModel(
            database: db,
            settingsStore: settings,
            tipCardsStore: tips
        ))
        configureAppearance()
    }

    private func configureAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            if settingsVM.settingsStore.firstLaunch && !ProcessInfo.processInfo.arguments.contains("-ui-testing-reset") {
                WelcomeOnboardingView()
                    .environmentObject(settingsVM)
            } else {
                RootContainerView(settingsVM: settingsVM, homeVM: homeVM, statsVM: statsVM)
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background {
                UIApplication.shared.isIdleTimerDisabled = false
            } else if phase == .active && settingsVM.settingsStore.keepScreenOn {
                UIApplication.shared.isIdleTimerDisabled = true
            }
        }
    }
}

public struct RootContainerView: View {
    @ObservedObject var settingsVM: SettingsViewModel
    @ObservedObject var homeVM: HomeViewModel
    @ObservedObject var statsVM: StatisticsViewModel
    @Environment(\.colorScheme) private var systemColorScheme

    private var resolvedTheme: AppThemeColors {
        let store = settingsVM.themeStore
        let _ = settingsVM.revision
        let isDark: Bool
        switch store.darkTheme {
        case 1: isDark = false
        case 2: isDark = true
        default: isDark = systemColorScheme == .dark
        }
        let seed = Color(argb: store.themeColorSeed)
        let scheme = MonetPaletteGenerator.scheme(
            seed: seed,
            isDark: isDark,
            amoled: store.amoledBlack,
            paletteStyle: store.themePaletteStyle
        )
        return AppThemeColors(scheme: scheme)
    }

    public var body: some View {
        let theme = resolvedTheme
        TabView {
            HomeView(viewModel: homeVM)
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .accessibilityIdentifier("tab_home")
            StatisticsView(viewModel: statsVM)
                .tabItem {
                    Label("Statistics", systemImage: "chart.bar.fill")
                }
                .accessibilityIdentifier("tab_statistics")
            MoreView()
                .tabItem {
                    Label("More", systemImage: "ellipsis.circle.fill")
                }
                .accessibilityIdentifier("tab_more")
        }
        .tint(theme.scheme.primary)
        .preferredColorScheme(theme.scheme.isDark ? .dark : .light)
        .environment(\.appTheme, theme)
        .environmentObject(settingsVM)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = settingsVM.settingsStore.keepScreenOn
            statsVM.refresh()
            homeVM.refresh()
        }
    }
}
