# SPDX-License-Identifier: GPL-3.0-only
# Feature Parity Mapping: LibreSudoku (Android Kotlin) to LibreSudoku (iOS Swift/SwiftUI)

Upstream repository: `https://github.com/kaajjo/LibreSudoku` @ `cc7730c991fbe0ec663e9e858b3eb35fa621b786` (~30,207 Kotlin source LOC).

## 1. Core Models & Constants

| Upstream Kotlin File | Swift Implementation | Notes |
|---|---|---|
| `core/Cell.kt` | `Core/CoreModels.swift` (`Cell`) | row, col, value, error, locked |
| `core/Cage.kt` | `Core/CoreModels.swift` (`Cage`) | id, sum, cells, size |
| `core/Note.kt` | `Core/CoreModels.swift` (`Note`) | row, col, value |
| `core/GameType.kt` | `Core/CoreModels.swift` (`GameType`) | 6x6, 9x9, 12x12, Killer6x6/9x9/12x12 |
| `core/GameDifficulty.kt` | `Core/CoreModels.swift` (`GameDifficulty`) | Unspecified, Simple, Easy, Moderate, Hard, Challenge (Extreme), Custom |
| `core/GameStatus.kt` | `Core/CoreModels.swift` (`GameStatus`) | IN_PROGRESS, WON, GIVEN_UP, MISTAKES_LIMIT_REACHED, LOST |
| `core/ClassicGameTypes.kt` | `Core/CoreModels.swift` (`ClassicGameTypes`) | baseType, isSupported, geometryOf |
| `core/Constants.kt` | `Core/CoreModels.swift` (`SudokuConstants`) | GitHub, issue, Weblate, Telegram, donation addresses |
| `core/PreferencesConstants.kt` | `Core/CoreModels.swift` (`EnumConstants`) | Exact default values and flags |

## 2. Solver, Parser & Utilities

| Upstream Kotlin File | Swift Implementation | Notes |
|---|---|---|
| `core/solver/SudokuSolver.kt` | `Core/SudokuSolver.swift` | Deterministic and retry-seeded DLX solve, 2-solution cap, budget handling |
| `core/solver/SolveResult.kt` | `Core/SudokuSolver.swift` (`SolveResult`) | success, impossible, budgetExceeded |
| `core/utils/SudokuParser.kt` | `Core/SudokuParsing.swift` (`SudokuParser`) | Radix-13 board and notes serialization, Killer cage JSON |
| `core/utils/SudokuUtils.kt` | `Core/SudokuParsing.swift` (`SudokuUtils`) | Candidates, dynamic validity, remaining counts, compute/auto-erase notes |
| `core/utils/UndoRedoManager.kt` | `Core/SudokuParsing.swift` (`UndoRedoManager`, `GameState`) | Full state stack with branch truncation |
| `core/utils/Extensions.kt` | `Core/SudokuParsing.swift` (`formattedDurationString`) | HH:MM:SS / MM:SS formatting |
| `core/utils/GlobalExceptionHandler.kt` | `Core/Diagnostics/CrashDiagnostics.swift` | Crash report store + GitHub issue URL builder |

## 3. Generator & DLX Exact Cover

| Upstream Kotlin File | Swift Implementation | Notes |
|---|---|---|
| `core/generator/dlx/DlxEngine.kt` | `Core/Dlx/DlxEngine.swift` | Bitmask Algorithm X with cached layouts, shuffled order, node limit |
| `core/generator/dlx/AlternativeCoverSearch.kt` | `Core/Dlx/ClueRemovalCheck.swift` (`AlternativeCoverSearch`) | Incremental displaced-row exact search for 12x12 |
| `core/generator/dlx/ClueExchanges.kt` | `Core/Dlx/ClueRemovalCheck.swift` (`ClueExchanges`) | Closed digit-swap cycle and band/stack line-swap detection |
| `core/generator/dlx/ClueRemovalCheck.kt` | `Core/Dlx/ClueRemovalCheck.swift` (`ClueRemovalCheck`) | Singles propagation and exact alternative check |
| `core/generator/dlx/ShuffledClueRemoval.kt` | `Core/Dlx/ClueRemovalCheck.swift` (`ShuffledClueRemoval`) | Multi-pass solution reuse with CHOICE_TWO and SHUFFLED orders |
| `core/generator/dlx/ClassicPuzzleGenerator.kt` | `Core/Dlx/ClassicPuzzleGenerator.swift` | Top-K weighted removal with sparse preference |
| `core/generator/dlx/DlxGenerator.kt` | `Core/Dlx/ClassicPuzzleGenerator.swift` (`DlxGenerator`) | Search session and API facade |
| `core/generator/GenerationProfile.kt` | `Core/Dlx/ClassicPuzzleGenerator.swift` (`GenerationProfile`, `ClassicGenerationProfiles`) | Exact hole ranges, topK, attempt limits, removal plans |
| `core/generator/CageGenerator.kt` | `Core/Generator/GamePuzzleGenerator.swift` (`CageGenerator`) | Dense-prefix free-cell pool, unique-digit neighbor sampling |
| `core/generator/ClassicPuzzleController.kt` | `Core/Generator/GamePuzzleGenerator.swift` (`ClassicPuzzleController`) | Budgeted, rated puzzle search with time limit and statistics |
| `core/generator/GamePuzzleGenerator.kt` | `Core/Generator/GamePuzzleGenerator.swift` (`GamePuzzleGenerator`) | Routes classic vs Killer variants |
| `core/generator/GeneratedPuzzle.kt` | `Core/Generator/GamePuzzleGenerator.swift` (`GeneratedPuzzle`) | Puzzle, solution, difficulty, metadata, cages |

## 4. Logical Rating Engine (35 Techniques)

| Upstream Kotlin File | Swift Implementation | Notes |
|---|---|---|
| `core/generator/rating/Models.kt` | `Core/Rating/Models.swift` | `SudokuGeometry`, `LogicTier`, 35 `Technique` cases, `LogicalStep`, `CageStep`, `EvaluationControl`, `LogicReport`, `LogicalRating`, `Topology`, bit/combination helpers |
| `core/generator/rating/LogicalState.kt` | `Core/Rating/LogicalState.swift` | Incremental position/placed/empty/hidden-single indexing, candidate removal, `blockageAfter` |
| `core/generator/rating/BasicTechniques.kt` | `Core/Rating/BasicTechniques.swift` | Full House, Naked Single, Hidden Single, Naked/Hidden pairs/triples/quads, Pointing/Claiming locked candidates |
| `core/generator/rating/FishAndWings.kt` | `Core/Rating/FishAndWings.swift` | X-Wing, Swordfish, Jellyfish, Finned X-Wing, XY-Wing, XYZ-Wing, W-Wing |
| `core/generator/rating/SingleDigitPatterns.kt` | `Core/Rating/SingleDigitPatterns.swift` | Skyscraper, Two-string kite, Empty rectangle, Color wrap, Color trap |
| `core/generator/rating/Chains.kt` | `Core/Rating/Chains.swift` | Static implication graph BFS for X-Chain, XY-Chain, Discontinuous AIC |
| `core/generator/rating/AlsTechniques.kt` | `Core/Rating/AlsTechniques.swift` | Disjoint ALS-XZ |
| `core/generator/rating/ForcingChain.kt` | `Core/Rating/ForcingChain.swift` | Forcing chain search/refutation and step pruning |
| `core/generator/rating/LogicalRater.kt` | `Core/Rating/LogicalRater.swift` | Cumulative tiered passes, prefix replay, accurate/rated classification |
| `core/generator/rating/RatingPolicy.kt` | `Core/Rating/LogicalRater.swift` (`RatingPolicy`) | Exact weights, strength ranks, 9x9 score thresholds, 6x6 label policy |
| `core/generator/rating/ClassicDifficultyAdapter.kt` | `Core/Rating/RatingMetadata.swift` (`ClassicDifficultyAdapter`) | Known-unique and candidate evaluation |
| `core/generator/rating/RatingMetadata.kt` | `Core/Rating/RatingMetadata.swift` | Stable name-based serialization/deserialization |

## 5. Smart Hints & Walkthrough Guides

| Upstream Kotlin File | Swift Implementation | Notes |
|---|---|---|
| `core/hint/HintSettings.kt` | `Core/Hint/CageCombinations.swift` (`HintLevel`, `HintSettings`) | Levels, flags, `allowForcingChains` |
| `core/hint/CageCombinations.kt` | `Core/Hint/CageCombinations.swift` | Cage verification, sum analysis, dynamic programming prefix cache, `inspectCage` |
| `core/hint/CageConflict.kt` | `Core/Hint/CageCombinations.swift` (`CageConflict`, `conflict`) | Duplicate, wrong total, out-of-range, last blocked, no assignment |
| `core/hint/SmartHint.kt` | `Core/Hint/SmartHint.swift` | Protocol types: Correction, Deduction, Unavailable, earlier() rollback, updateNotes() |
| `core/hint/SmartHintEngine.kt` | `Core/Hint/SmartHintEngine.swift` | Wrong entry checking, cage moves, singles, rater afterSingles, forcing chains |
| `ui/components/board/BoardHint.kt` | `HintGuide/BoardHint.swift` | Region, support, focus, blocked, candidates, primary/secondary, links, removals, mistake |
| `ui/game/hint/HintGuide.kt` | `HintGuide/HintGuide.swift` | Full 3-step walkthrough (look/reason/move), pattern details, note preview, earlier review |
| `ui/game/hint/HintDetails.kt` | `HintGuide/HintGuide.swift` | Wing cases, X-Wing cases, fish lines, rectangle cases, color pairs, ALS, chain links |
| `ui/game/hint/CageGuide.kt` | `HintGuide/HintGuide.swift` | Cage pair, single-cell cage, combination sets, cage correction guides |
| `ui/game/hint/ForcingGuide.kt` | `HintGuide/HintGuide.swift` | Multi-page forcing chain walkthrough and contradiction pages |

## 6. Sharing & File Import

| Upstream Kotlin File | Swift Implementation | Notes |
|---|---|---|
| `core/sharing/PuzzleShareCodec.kt` | `Core/Sharing/PuzzleShareCodec.swift` | Exact bit-packing v1 format, Base64URL, CRC32 |
| `core/sharing/SharedCages.kt` | `Core/Sharing/PuzzleShareCodec.swift` (`SharedCages`) | Link mask, union-find components, sum validation |
| `core/parser/FileImportParser.kt` | `Core/Parsing/FileImportParsers.swift` | GZIP/JSON/XML/SDM auto-detection |
| `core/parser/SdmParser.kt` | `Core/Parsing/FileImportParsers.swift` (`SdmParser`) | SDM import & export |
| `core/parser/GsudokuParser.kt` | `Core/Parsing/FileImportParsers.swift` (`GsudokuParser`) | `.1gsudoku` XML parser |
| `core/parser/OpenSudokuParser.kt` | `Core/Parsing/FileImportParsers.swift` (`OpenSudokuParser`) | XML v1-3 and `cells_data` versions 1-5 |
| `core/parser/OpenSudokuV4Parser.kt` | `Core/Parsing/FileImportParsers.swift` (`OpenSudokuV4Parser`) + `GzipDecompressor.swift` | JSON + GZIP v4 import |

## 7. Database, Backup & Preferences

| Upstream Kotlin File | Swift Implementation | Notes |
|---|---|---|
| `data/database/model/*.kt` | `Data/Models/DatabaseModels.swift` | Folder, FolderWithCount, SudokuBoard, SavedGame, GameResult, PuzzleMatch, RecentGame, Record, RecordTimes |
| `data/database/AppDataBase.kt` & DAOs/projections | `Data/Database/SQLiteDatabase.swift` | Full SQLite3 schema, v7->v8 migration, streak interruption, record hiding, folder detach/cascade |
| `data/database/GameStatusMigration.kt` & `data/LegacySavedGame.kt` | `Data/Backup/BackupModels.swift` | Legacy status recovery and migration |
| `data/backup/BackupData.kt` & `SavedGameBackup.kt` | `Data/Backup/BackupModels.swift` | BackupFile/BackupData v3, v1/v2 in-memory upgrade, records merge |
| `data/backup/SettingsBackup.kt` | `Data/Backup/BackupModels.swift` (`SettingsBackup`) | Full settings export/apply |
| `data/backup/BackupWorker.kt` & `BackupFiles.kt` | `Data/UseCase/UseCases.swift` + `ViewModels/SharingAndBackupViewModels.swift` (`BackupFileManager`) | Manual read/write and auto-backup pruning |
| `data/datastore/AppSettingsManager.kt` & `ThemeSettingsManager.kt` & `TipCardsDataStore.kt` | `Data/Datastore/SettingsStore.swift` | UserDefaults-backed `SettingsStore`, `ThemeSettingsStore`, `TipCardsStore` |
| `domain/usecase/*.kt` | `Data/UseCase/UseCases.swift` | `SaveGameUseCase`, `CreateBackupUseCase`, `ImportPuzzlesUseCase`, `winStreak`, `gameStatistics` |

## 8. ViewModels & State

| Upstream Kotlin File | Swift Implementation | Notes |
|---|---|---|
| `ui/home/HomeViewModel.kt` | `ViewModels/HomeViewModel.swift` | Selection persistence, cycling, generation start |
| `ui/game/GameViewModel.kt` | `ViewModels/GameViewModel.swift` | Full state machine matching `GameUiEvent`/`GameUiSideEffect`/`GameUiState` |
| `ui/components/generation/GenerationSession.kt` | `ViewModels/GenerationSession.swift` | Batch generation, validation of rating/uniqueness, retry/cancel |
| `ui/folders/FoldersViewModel.kt` & `ExploreFolderViewModel.kt` | `ViewModels/FoldersViewModels.swift` | Folder CRUD, batch generation, selection mode, move/remove |
| `ui/create_edit_sudoku/CreateSudokuViewModel.kt` | `ViewModels/CreateSudokuViewModel.swift` | Custom puzzle editor, string import, unique-solution check |
| `ui/statistics/StatisticsViewModel.kt` | `ViewModels/StatisticsViewModel.swift` | Overall stats, streaks, filterable leaderboard, tip cards |
| `ui/gameshistory/GamesHistoryViewModel.kt` & `SavedGameViewModel.kt` | `ViewModels/HistoryViewModel.swift` | Sorting, filtering, saved game details and progress |
| `ui/import_from_file/ImportFromFileViewModel.kt` | `ViewModels/SharingAndBackupViewModels.swift` | File parsing preview and folder import |
| `ui/sharing/ImportPuzzleViewModel.kt` & `PuzzleLink.kt` | `ViewModels/SharingAndBackupViewModels.swift` | Link validation, preview, resume detection, folder picker |
| `ui/backup/BackupScreenViewModel.kt` | `ViewModels/SharingAndBackupViewModels.swift` | Backup/restore dialogs, auto-backup interval/retention |
| `ui/settings/*/*ViewModel.kt` | `ViewModels/SharingAndBackupViewModels.swift` (`SettingsViewModel`) | Unified reactive settings view model |

## 9. UI Screens & Components

| Upstream Compose Screen | SwiftUI View / File | Notes |
|---|---|---|
| `ui/components/board/Board*.kt` | `Components/SudokuBoardView.swift` + `Core/BoardGeometry.swift` | Single Canvas renderer: grid, section lines, selection, identical/cross highlight, notes, Killer cages, hint overlays, inference links, gestures |
| `ui/theme/Theme.kt` & `SudokuBoardTheme.kt` & `Color.kt` | `Theme/MonetColor.swift` | 9 Monet palette styles + custom seed + light/dark/AMOLED |
| `ui/game/GameScreen.kt` & `components/*` | `Views/GameView.swift` | Board layout, top bar, timer/pause, mistakes, menu, toolbar, notes menu, number keyboard (6/9/12), smart hint panel, completion overlay, first-game tour, QR share sheet |
| `ui/home/HomeScreen.kt` | `Views/HomeView.swift` | Variant & difficulty pickers, win streak card, new game + confirmation, recent games, generation dialog |
| `ui/statistics/StatisticsScreen.kt` | `Views/StatisticsView.swift` | Stats grid, streaks card, records leaderboard with bar chart and filters |
| `ui/folders/FoldersScreen.kt` & `explore_folder/ExploreFolderScreen.kt` | `Views/FoldersAndHistoryViews.swift` | Folder list/create/rename/delete, folder exploration, generate batch sheet, file import |
| `ui/gameshistory/GamesHistoryScreen.kt` & `SavedGameScreen.kt` | `Views/FoldersAndHistoryViews.swift` | Sort/filter controls, saved game details & continue |
| `ui/create_edit_sudoku/CreateSudokuScreen.kt` & `import_from_file/*` | `Views/CreateSudokuView.swift` | Custom Sudoku creator, string loader, file import preview |
| `ui/sharing/ImportPuzzleScreen.kt` & `SharePuzzleSheet.kt` | `Views/GameView.swift` + `Views/CreateSudokuView.swift` | QR code share sheet + link importer |
| `ui/learn/*` | `Views/LearnAndTutorialsView.swift` + `Tutorials/TutorialData.swift` + `Tutorials/InteractiveTutorialSession.swift` | Sudoku & App tabs, 4 visual lessons, interactive quiz catalog |
| `ui/backup/BackupScreen.kt` | `Views/BackupView.swift` | File export/import, restore dialog, auto-backup settings |
| `ui/settings/*` & `ui/more/*` & `ui/onboarding/*` | `Views/SettingsAndMoreViews.swift` + `Views/OnboardingAndLanguageViews.swift` | All settings categories, About/donations, More menu, Welcome onboarding, language info |

## 10. Upstream Tests Ported & Extended

| Upstream Test Group | Swift Test Suite | Coverage |
|---|---|---|
| `DlxEngineTest`, `DlxGeneratorTest`, `BoardSolveTest`, `ClassicPuzzleControllerTest`, `KillerGenerationTest` | `EngineCoreTests`, `AdvancedEngineAndUtilitiesTests` | 6x6/9x9/12x12 uniqueness, impossible/conflict/budget, Killer cages, profiles |
| `SmartHintEngineTest`, `CageCombinationsTest`, `CageConflictTest`, `HintGuideTest` | `RatingAndHintTests` | Naked/hidden singles, full house, corrections, blockages, forcing chains, cage analysis, HintGuide |
| `PuzzleShareCodecTest`, `SudokuParserTest`, `FileImportParserTest`, `OpenSudokuParserTest` | `SharingAndParsingTests` | Classic/Killer URI round-trip, CRC tamper rejection, SDM, OpenSudoku XML v1-3, Gsudoku, OpenSudoku v4 |
| `SavedGameLifecycleTest`, `GameStatsMigrationTest`, `HintSettingsBackupTest`, `CreateBackupUseCaseTest`, `ImportPuzzlesUseCaseTest` | `DatabaseAndBackupTests` | Folder cascade/detach, streak interruption, record hiding, backup v1/v2/v3, pruning |
| `GameViewModelTest`, `GameViewModelHintTest`, `CreateSudokuViewModelTest`, `ImportPuzzleViewModelTest`, `GameStatisticsTest` | `ViewModelsTests` | End-to-end ViewModel state machines, win flow, hints, import/folders, submission validation |
| Android Compose UI tests | `UITests/LibreSudokuUITests/LibreSudokuUITests.swift` | Real XCUITests for Home, 6x6/9x9 games, entry/undo/redo/pause/hint, Folders, Custom Sudoku, Learn, Settings |
