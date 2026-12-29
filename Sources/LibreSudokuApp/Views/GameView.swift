// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins
import LibreSudokuCore

public struct GameView: View {
    @ObservedObject var viewModel: GameViewModel
    @EnvironmentObject var settingsVM: SettingsViewModel
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var hintStepIndex: Int = 0
    @State private var showHintDetails: Bool = false
    @State private var hintDetailIndex: Int = 0
    @State private var showReviewPrior: Bool = false
    @State private var reviewPriorIndex: Int = 0
    @State private var showFirstGameTour: Bool = true
    @State private var copiedToast: String?
    @State private var savedQRImage: UIImage?
    @State private var qrLinkString: String?
    @State private var qrErrorString: String?

    public init(viewModel: GameViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let state = viewModel.uiState
        GeometryReader { geo in
            let wide = geo.size.width >= 560 && geo.size.width >= geo.size.height * 0.85
            ZStack {
                theme.scheme.background.ignoresSafeArea()

                if state.isLoading {
                    ProgressView("Loading…")
                        .foregroundColor(theme.scheme.onSurface)
                } else if let error = state.loadError {
                    VStack(spacing: 16) {
                        Text(error.message)
                            .multilineTextAlignment(.center)
                            .foregroundColor(theme.scheme.onSurface)
                        if error.canRetry {
                            Button("Retry") {
                                viewModel.sendEvent(.retryLoading)
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("game_retry_button")
                        }
                        Button("Back") { dismiss() }
                    }
                    .padding()
                } else {
                    VStack(spacing: 4) {
                        topBar(state: state)
                        if wide {
                            HStack(spacing: 16) {
                                boardArea(state: state)
                                    .frame(maxWidth: min(geo.size.width * 0.52, geo.size.height - 100))
                                VStack(spacing: 10) {
                                    if state.hint != nil {
                                        hintPanel(state: state)
                                    } else {
                                        actionPanel(state: state)
                                        numberKeyboard(state: state)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .padding(.horizontal, 12)
                        } else {
                            boardArea(state: state)
                                .padding(.horizontal, 8)
                                .padding(.top, 2)
                            Spacer(minLength: 4)
                            if state.hint != nil {
                                hintPanel(state: state)
                            } else if state.settings.funKeyboardOverNum {
                                actionPanel(state: state)
                                numberKeyboard(state: state)
                            } else {
                                numberKeyboard(state: state)
                                actionPanel(state: state)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }

                // Status / Completion overlay
                if state.status.isFinished && !state.showSolution && state.hint == nil {
                    completionOverlay(state: state)
                }

                // First game quick tour
                if state.settings.firstGame && showFirstGameTour && !state.isLoading && state.loadError == nil {
                    firstGameTourOverlay
                }

                // Copy toast
                if let toast = copiedToast {
                    VStack {
                        Spacer()
                        Text(toast)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(theme.scheme.onPrimaryContainer)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(theme.scheme.primaryContainer)
                            .clipShape(Capsule())
                            .padding(.bottom, 24)
                    }
                    .transition(.opacity)
                }
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            viewModel.refreshSettings()
            viewModel.sendEvent(.screenResumed)
        }
        .onDisappear {
            viewModel.sendEvent(.screenPaused)
        }
        .sheet(isPresented: Binding(
            get: { viewModel.uiState.boardToShare != nil },
            set: { if !$0 { viewModel.sendEvent(.setShareSheetVisible(false)) } }
        )) {
            shareSheet(state: viewModel.uiState)
        }
        .confirmationDialog(
            "Reset the game",
            isPresented: Binding(
                get: { viewModel.uiState.restartDialog },
                set: { if !$0 { viewModel.sendEvent(.dismissRestartDialog) } }
            ),
            titleVisibility: .visible
        ) {
            Button("Yes", role: .destructive) { viewModel.sendEvent(.confirmRestart) }
            Button("No", role: .cancel) { viewModel.sendEvent(.dismissRestartDialog) }
        } message: {
            Text("Want to reset the current puzzle?")
        }
        .alert(
            "Give up",
            isPresented: Binding(
                get: { viewModel.uiState.giveUpDialog },
                set: { if !$0 { viewModel.sendEvent(.dismissGiveUpDialog) } }
            )
        ) {
            Button("Yes", role: .destructive) { viewModel.sendEvent(.confirmGiveUp) }
            Button("No", role: .cancel) { viewModel.sendEvent(.dismissGiveUpDialog) }
        } message: {
            Text("Do you want to give up? If you give up, you will be able to see the final solution")
        }
    }

    // MARK: - Top Bar

    private func topBar(state: GameUiState) -> some View {
        HStack(spacing: 8) {
            Button {
                viewModel.sendEvent(.navigateBack)
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
                    .frame(width: 40, height: 40)
            }
            .accessibilityIdentifier("game_back_button")

            Spacer()

            if state.settings.timerEnabled {
                Button {
                    viewModel.sendEvent(.togglePause)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: state.gamePlaying ? "pause.fill" : "play.fill")
                            .font(.caption)
                        Text(state.timeText)
                            .font(.system(.body, design: .monospaced).weight(.semibold))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(theme.scheme.surfaceVariant)
                    .clipShape(Capsule())
                }
                .foregroundColor(theme.scheme.onSurface)
                .accessibilityIdentifier("game_timer_pause_button")
            }

            if state.settings.mistakesLimit {
                Text("Mistakes \(state.mistakesCount)/\(EnumConstants.mistakesLimit)")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(state.mistakesCount > 0 ? theme.errorColor : theme.scheme.onSurfaceVariant)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(theme.scheme.surfaceVariant)
                    .clipShape(Capsule())
                    .accessibilityIdentifier("game_mistakes_label")
            }

            Spacer()

            Menu {
                if !state.status.isFinished {
                    Button(role: .destructive) {
                        viewModel.sendEvent(.showGiveUpDialog)
                    } label: {
                        Label("Give up", systemImage: "flag.fill")
                    }
                    Button {
                        viewModel.sendEvent(.showRestartDialog)
                    } label: {
                        Label("Reset the game", systemImage: "arrow.counterclockwise")
                    }
                }
                Button {
                    viewModel.sendEvent(.openSettings)
                    settingsVM.notifyChanged()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                Button {
                    viewModel.sendEvent(.exportBoard)
                } label: {
                    Label("Export", systemImage: "doc.on.doc")
                }
                Button {
                    viewModel.sendEvent(.setShareSheetVisible(true))
                } label: {
                    Label("Share QR code", systemImage: "qrcode")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.title3.weight(.semibold))
                    .frame(width: 40, height: 40)
            }
            .accessibilityIdentifier("game_menu_button")
        }
        .foregroundColor(theme.scheme.onSurface)
        .padding(.top, 4)
    }

    // MARK: - Board Area

    private func boardArea(state: GameUiState) -> some View {
        let hintBoard: BoardHint? = currentHintBoard(state: state)
        return SudokuBoardView(
            board: state.gameBoard,
            gameType: state.gameType == .unspecified ? .default9x9 : state.gameType,
            notes: state.renderNotes ? state.notes : [],
            cages: state.cages,
            selectedCell: state.currCell,
            selectedDigit: state.digitFirstNumber > 0 ? state.digitFirstNumber : 0,
            settings: state.settings,
            theme: theme,
            highlightIdentical: settingsVM.settingsStore.highlightIdentical && !state.status.isFinished,
            monetBoardAccent: settingsVM.themeStore.monetSudokuBoard,
            crossHighlight: settingsVM.themeStore.boardCrossHighlight || state.settings.positionLines,
            hintBoard: hintBoard,
            showSolution: state.showSolution,
            solvedBoard: state.solvedBoard,
            onCellTap: { r, c, longTap in
                viewModel.sendEvent(.cellTapped(row: r, col: c, longTap: longTap))
            }
        )
    }

    private func currentHintBoard(state: GameUiState) -> BoardHint? {
        guard let session = state.hint, let result = session.result else { return nil }
        let builder = HintGuideBuilder(
            type: state.gameType,
            grid: state.gameBoard,
            notes: state.notes,
            notesVisible: state.renderNotes
        )
        if let guide = builder.build(result) {
            if showHintDetails, let details = guide.details, !details.pages.isEmpty {
                let safeIdx = min(max(0, hintDetailIndex), details.pages.count - 1)
                return details.pages[safeIdx].board
            }
            if showReviewPrior, let ded = result as? SmartHintDeduction, !ded.priorSteps.isEmpty {
                let idx = min(max(0, reviewPriorIndex), ded.priorSteps.count - 1)
                return builder.review(ded, index: idx).board
            }
            switch hintStepIndex {
            case 0: return guide.look.board
            case 1: return guide.reason.board
            default: return guide.move.board
            }
        }
        return nil
    }

    // MARK: - Action Panel (Toolbar + Notes menu)

    private func actionPanel(state: GameUiState) -> some View {
        VStack(spacing: 6) {
            if state.showNotesMenu {
                HStack(spacing: 6) {
                    Button("Compute notes") {
                        viewModel.sendEvent(.computeNotes)
                        viewModel.sendEvent(.setNotesMenuVisible(false))
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(theme.scheme.primaryContainer)
                    .foregroundColor(theme.scheme.onPrimaryContainer)
                    .clipShape(Capsule())

                    Button("Clear notes") {
                        viewModel.sendEvent(.clearNotes)
                        viewModel.sendEvent(.setNotesMenuVisible(false))
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(theme.scheme.surfaceVariant)
                    .foregroundColor(theme.scheme.onSurface)
                    .clipShape(Capsule())

                    Button(state.renderNotes ? "Hide notes" : "Show notes") {
                        viewModel.sendEvent(.toggleRenderNotes)
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(theme.scheme.surfaceVariant)
                    .foregroundColor(theme.scheme.onSurface)
                    .clipShape(Capsule())
                    .accessibilityIdentifier("action_toggle_render_notes")
                }
                .padding(.bottom, 2)
            }

            HStack(spacing: 6) {
                toolbarButton(
                    icon: "arrow.uturn.backward",
                    label: "Undo",
                    toggled: false,
                    id: "toolbar_undo"
                ) {
                    viewModel.sendEvent(.toolbarClicked(.undo))
                }

                toolbarButton(
                    icon: "pencil",
                    label: "Notes",
                    toggled: state.notesToggled,
                    id: "toolbar_notes"
                ) {
                    viewModel.sendEvent(.toolbarClicked(.note))
                }
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                        viewModel.sendEvent(.setNotesMenuVisible(!state.showNotesMenu))
                    }
                )

                if !state.settings.disableHints {
                    toolbarButton(
                        icon: state.settings.advancedHintEnabled ? "lightbulb" : "lightbulb.fill",
                        label: "Hint",
                        toggled: false,
                        id: "toolbar_hint"
                    ) {
                        if state.settings.advancedHintEnabled {
                            hintStepIndex = 0
                            showHintDetails = false
                            showReviewPrior = false
                            viewModel.sendEvent(.requestAdvancedHint)
                        } else {
                            viewModel.sendEvent(.revealSelectedCell)
                        }
                    }
                }

                toolbarButton(
                    icon: "eraser",
                    label: "Erase",
                    toggled: state.eraseButtonToggled,
                    id: "toolbar_erase"
                ) {
                    viewModel.sendEvent(.toolbarClicked(.remove))
                }

                toolbarButton(
                    icon: "arrow.uturn.forward",
                    label: "Redo",
                    toggled: false,
                    id: "toolbar_redo"
                ) {
                    viewModel.sendEvent(.toolbarClicked(.redo))
                }
            }
            .padding(.horizontal, 8)
        }
    }

    private func toolbarButton(
        icon: String,
        label: String,
        toggled: Bool,
        id: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                Text(label)
                    .font(.system(size: 10, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(toggled ? theme.scheme.primaryContainer : theme.scheme.surfaceVariant)
            .foregroundColor(toggled ? theme.scheme.onPrimaryContainer : theme.scheme.onSurface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .accessibilityIdentifier(id)
    }

    // MARK: - Number Keyboard

    private func numberKeyboard(state: GameUiState) -> some View {
        let size = state.size
        let remaining: [Int]? = state.settings.remainingUse && !state.remainingUsesList.isEmpty ? state.remainingUsesList : nil
        return Group {
            if size == 12 {
                VStack(spacing: 4) {
                    HStack(spacing: 2) {
                        ForEach(1...6, id: \.self) { num in
                            keyboardKey(num: num, size: size, remaining: remaining, selected: state.digitFirstNumber == num || state.currCell.value == num)
                        }
                    }
                    HStack(spacing: 2) {
                        ForEach(7...12, id: \.self) { num in
                            keyboardKey(num: num, size: size, remaining: remaining, selected: state.digitFirstNumber == num || state.currCell.value == num)
                        }
                    }
                }
                .padding(.horizontal, 4)
            } else {
                HStack(spacing: 2) {
                    ForEach(1...max(6, size), id: \.self) { num in
                        keyboardKey(num: num, size: size, remaining: remaining, selected: state.digitFirstNumber == num || state.currCell.value == num)
                    }
                }
                .padding(.horizontal, 4)
            }
        }
    }

    private func keyboardKey(num: Int, size: Int, remaining: [Int]?, selected: Bool) -> some View {
        let count = (remaining != nil && num >= 1 && num <= remaining!.count) ? remaining![num - 1] : nil
        let hidden = count != nil && count! <= 0
        return Button {
            viewModel.sendEvent(.numberTapped(number: num, longTap: false))
        } label: {
            VStack(spacing: 0) {
                Text(String(num, radix: 16).uppercased())
                    .font(.system(size: count != nil ? 22 : 28, weight: .bold, design: .rounded))
                if let c = count {
                    Text("\(c)")
                        .font(.system(size: 11, weight: .medium))
                        .opacity(0.8)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: size == 12 ? 44 : 52)
            .background(selected ? theme.scheme.primary.opacity(0.22) : Color.clear)
            .foregroundColor(theme.scheme.onSurface)
            .clipShape(Circle())
            .opacity(hidden ? 0.0 : 1.0)
        }
        .disabled(hidden)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                if !hidden {
                    viewModel.sendEvent(.numberTapped(number: num, longTap: true))
                }
            }
        )
        .accessibilityIdentifier("num_\(num)")
    }

    // MARK: - Hint Panel

    private func hintPanel(state: GameUiState) -> some View {
        let session = state.hint
        let builder = HintGuideBuilder(
            type: state.gameType,
            grid: state.gameBoard,
            notes: state.notes,
            notesVisible: state.renderNotes
        )
        return VStack(alignment: .leading, spacing: 8) {
            if let result = session?.result {
                if let guide = builder.build(result) {
                    HStack {
                        Text(guide.title)
                            .font(.headline)
                            .foregroundColor(theme.scheme.primary)
                        Spacer()
                        Button("Hint options") {
                            viewModel.sendEvent(.cancelAdvancedHint)
                            viewModel.sendEvent(.openHintSettings)
                        }
                        .font(.caption.weight(.semibold))
                        Button("Close") {
                            viewModel.sendEvent(.cancelAdvancedHint)
                        }
                        .font(.caption.weight(.semibold))
                        .accessibilityIdentifier("hint_close_button")
                    }

                    if showHintDetails, let details = guide.details, !details.pages.isEmpty {
                        let safeIdx = min(max(0, hintDetailIndex), details.pages.count - 1)
                        let page = details.pages[safeIdx]
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                if let pageTitle = page.title {
                                    Text(pageTitle).font(.subheadline.weight(.semibold))
                                }
                                Text(page.text)
                                    .font(.subheadline)
                                    .foregroundColor(theme.scheme.onSurface)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 110)

                        HStack {
                            Button("Back to explanation") {
                                showHintDetails = false
                            }
                            Spacer()
                            Text("Step \(safeIdx + 1) of \(details.pages.count)")
                                .font(.caption)
                                .foregroundColor(theme.scheme.onSurfaceVariant)
                            Spacer()
                            Button("Next") {
                                if safeIdx + 1 < details.pages.count {
                                    hintDetailIndex = safeIdx + 1
                                } else {
                                    showHintDetails = false
                                }
                            }
                        }
                        .font(.caption.weight(.semibold))
                    } else {
                        let activeFrame: HintFrame = {
                            if showReviewPrior, let ded = result as? SmartHintDeduction, !ded.priorSteps.isEmpty {
                                let idx = min(max(0, reviewPriorIndex), ded.priorSteps.count - 1)
                                return builder.review(ded, index: idx)
                            }
                            switch hintStepIndex {
                            case 0: return guide.look
                            case 1: return guide.reason
                            default: return guide.move
                            }
                        }()

                        ScrollView {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(showReviewPrior ? "Earlier deductions" : stepHeader(step: hintStepIndex))
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(theme.scheme.onSurfaceVariant)
                                if let frameTitle = activeFrame.title {
                                    Text(frameTitle).font(.subheadline.weight(.semibold))
                                }
                                Text(activeFrame.text)
                                    .font(.subheadline)
                                    .foregroundColor(theme.scheme.onSurface)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 96)

                        HStack(spacing: 8) {
                            if hintStepIndex > 0 || showReviewPrior {
                                Button(showReviewPrior ? "Back to hint" : "Previous") {
                                    if showReviewPrior {
                                        showReviewPrior = false
                                    } else {
                                        hintStepIndex -= 1
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            if let details = guide.details, !details.pages.isEmpty {
                                Button(details.action) {
                                    hintDetailIndex = 0
                                    showHintDetails = true
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            if let ded = result as? SmartHintDeduction, !ded.priorSteps.isEmpty {
                                Button("Earlier deductions") {
                                    reviewPriorIndex = max(0, ded.priorSteps.count - 1)
                                    showReviewPrior = true
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .accessibilityIdentifier("hint_prior_button")
                            }
                            Spacer()
                            if hintStepIndex < 2 && !showReviewPrior {
                                Button("Next") {
                                    hintStepIndex += 1
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .accessibilityIdentifier("hint_next_button")
                            } else {
                                Button(guide.action) {
                                    viewModel.sendEvent(.applyAdvancedHint)
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .accessibilityIdentifier("hint_apply_button")
                            }
                        }
                    }
                } else {
                    // Unavailable hint
                    let unavailable = (result as? SmartHintUnavailable) ?? .stalled
                    HStack {
                        Text("Smart hint").font(.headline).foregroundColor(theme.scheme.primary)
                        Spacer()
                        Button("Close") { viewModel.sendEvent(.cancelAdvancedHint) }
                            .font(.caption.weight(.semibold))
                    }
                    Text(unavailable.message)
                        .font(.subheadline)
                        .foregroundColor(theme.scheme.onSurface)
                    HStack {
                        if let target = state.revealTarget, !state.settings.disableHints {
                            Button("Reveal \(String(target.value, radix: 16).uppercased()) (+30 s)") {
                                viewModel.sendEvent(.revealSelectedCell)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        Spacer()
                        Button("Hint settings") {
                            viewModel.sendEvent(.cancelAdvancedHint)
                            viewModel.sendEvent(.openHintSettings)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Looking for a logical move…")
                        .font(.subheadline)
                        .foregroundColor(theme.scheme.onSurface)
                    Spacer()
                    Button("Close") { viewModel.sendEvent(.cancelAdvancedHint) }
                        .font(.caption.weight(.semibold))
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(theme.scheme.surfaceVariant)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 8)
    }

    private func stepHeader(step: Int) -> String {
        switch step {
        case 0: return "Where to look"
        case 1: return "Explain"
        default: return "Your move"
        }
    }

    // MARK: - Completion Overlay

    private func completionOverlay(state: GameUiState) -> some View {
        VStack(spacing: 12) {
            Text(state.status.message)
                .font(.title2.weight(.bold))
                .foregroundColor(state.status == .won ? theme.scheme.primary : theme.errorColor)

            if state.status == .won {
                Text("Puzzle completed! You can stay here or return to the main menu.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundColor(theme.scheme.onSurfaceVariant)

                HStack(spacing: 8) {
                    statPill("Current: \(state.timeText)")
                    if let rt = state.recordTimes {
                        statPill("Avg.: \(Int64(rt.average).formattedDurationString())")
                        statPill("Best: \(rt.best.formattedDurationString())")
                    }
                }
            }

            HStack(spacing: 8) {
                statPill("\(state.gameDifficulty.displayName) \(state.gameType.displayName)")
                statPill("Hints: \(state.hintsUsed)")
                statPill("Mistakes: \(state.mistakesMade)")
                statPill("Notes: \(state.notesTaken)")
            }
            .multilineTextAlignment(.center)

            Button(state.showSolution ? "Show mine" : "Show solution") {
                viewModel.sendEvent(.toggleSolution)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("toggle_solution_button")

            HStack(spacing: 12) {
                if state.status == .won {
                    Button("Stay") {}
                        .buttonStyle(.bordered)
                    Button("Exit") {
                        viewModel.sendEvent(.navigateBack)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("game_exit_button")
                } else {
                    Button("Exit") {
                        viewModel.sendEvent(.navigateBack)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: 360)
        .background(theme.scheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(radius: 12)
        .padding()
        .accessibilityIdentifier("game_completion_overlay")
    }

    private func statPill(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(theme.scheme.surfaceVariant)
            .foregroundColor(theme.scheme.onSurface)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - First Game Tour

    private var firstGameTourOverlay: some View {
        VStack(spacing: 14) {
            Text("Quick tour")
                .font(.title3.weight(.bold))
                .foregroundColor(theme.scheme.primary)
            Text("Tap a cell and choose a number, or select a number first and tap cells. Use the pencil button to add notes, and the lightbulb for hints.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundColor(theme.scheme.onSurface)
            Button("Got it") {
                showFirstGameTour = false
                viewModel.sendEvent(.firstGameFinished)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("first_game_got_it")
        }
        .padding(20)
        .frame(maxWidth: 320)
        .background(theme.scheme.surfaceVariant)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(radius: 10)
        .padding()
    }

    // MARK: - QR Share Sheet

    private func shareSheet(state: GameUiState) -> some View {
        VStack(spacing: 16) {
            Text("Share QR code")
                .font(.title3.weight(.bold))
            Text("Only the original puzzle is shared")
                .font(.caption)
                .foregroundColor(.secondary)

            if let board = state.boardToShare {
                if let link = qrLinkString, let img = savedQRImage {
                    Image(uiImage: img)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .padding(12)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    Text(link)
                        .font(.caption2.monospaced())
                        .lineLimit(3)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                } else if let err = qrErrorString {
                    Text(err)
                        .foregroundColor(theme.errorColor)
                        .multilineTextAlignment(.center)
                        .padding()
                } else {
                    Button("Generate QR Code") {
                        generateQR(for: board)
                    }
                    .buttonStyle(.borderedProminent)
                }

                if let link = qrLinkString {
                    HStack {
                        Button("Copy link") {
                            UIPasteboard.general.string = link
                            copiedToast = "Link copied"
                            dismissToastSoon()
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Save PNG") {
                            if let img = savedQRImage {
                                UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
                                copiedToast = "QR code saved"
                                dismissToastSoon()
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            Spacer()
        }
        .padding(20)
        .onAppear {
            if let board = state.boardToShare {
                generateQR(for: board)
            }
        }
    }

    private func generateQR(for board: SudokuBoard) {
        do {
            let link = try PuzzleShareCodec.encode(board: board)
            qrLinkString = link
            qrErrorString = nil
            let filter = CIFilter.qrCodeGenerator()
            filter.message = Data(link.utf8)
            filter.correctionLevel = "M"
            if let output = filter.outputImage {
                let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
                let context = CIContext()
                if let cg = context.createCGImage(scaled, from: scaled.extent) {
                    savedQRImage = UIImage(cgImage: cg)
                }
            }
        } catch {
            qrErrorString = "Couldn’t create a QR code. The puzzle must have exactly one solution and valid clues."
        }
    }

    private func dismissToastSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            copiedToast = nil
        }
    }
}
