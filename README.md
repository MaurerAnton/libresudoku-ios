# SPDX-License-Identifier: GPL-3.0-only
# LibreSudoku for iOS

[![CI](https://github.com/MaurerAnton/libresudoku-ios/actions/workflows/ci.yml/badge.svg)](https://github.com/MaurerAnton/libresudoku-ios/actions/workflows/ci.yml)
[![License: GPL-3.0-only](https://img.shields.io/badge/License-GPL--3.0--only-blue.svg)](LICENSE)

Native Swift and SwiftUI iOS port of **LibreSudoku** (`kaajjo/LibreSudoku`, commit `cc7730c`).

## Features

- **Full Sudoku Engine (`LibreSudokuCore`)**
  - 6x6, 9x9, and 12x12 boards in both Classic and Killer Sudoku variants.
  - Exact-cover DLX solver (`DlxEngine`) with deterministic and random search orders, node budgets, and uniqueness detection.
  - Weighted and shuffled clue-removal generator (`ClassicPuzzleGenerator`, `ShuffledClueRemoval`, `ClueRemovalCheck`, `ClueExchanges`, `AlternativeCoverSearch`, `DlxGenerator`, `ClassicPuzzleController`, `GamePuzzleGenerator`).
  - Killer Sudoku cage generator (`CageGenerator`) with connectivity, sum, and solution validation.
  - Full 35-technique logical rating engine (`LogicalRater`, `BasicTechniques`, `FishTechniques`, `WingTechniques`, `SingleDigitPatterns`, `ChainTechniques`, `AlsTechniques`, `ForcingChains`) with HoDoKu-inspired effort scoring (`RatingPolicy`) and `RatingMetadata` persistence.
  - Step-by-step `SmartHintEngine` with visual `BoardHint` regions, `HintGuideBuilder` walkthroughs (look, explain, move, cases, chain links, forcing chain pages, earlier deductions), and Killer cage combination inspection.
- **Gameplay & Persistence**
  - SQLite3 database (`AppDatabase`) matching upstream schema and v7-to-v8 migration for `Folder`, `board`, and `saved_game`.
  - Undo/redo history, notes, compute/clear notes, auto-erase notes, mistake checking modes (off, rule violations, compare with solution), 3-mistake limit, remaining uses, highlight identical/pairs, timer with pause & +30s reveal penalty, restart, give-up, and solution toggle.
  - Game move log & replay analysis (`GameMoveLog`, `GameReplayEngine`).
- **Import, Export, Sharing & Backup**
  - File importers: `.sdm`, OpenSudoku XML v1-v3 (including legacy `cells_data` versions 1-5), Sudoku 10'000 XML (`.1gsudoku`), and OpenSudoku v4 JSON (plain and gzip-compressed).
  - Exporters: SDM, OpenSudoku XML, and Sudoku 10'000 XML.
  - `PuzzleShareCodec` bit-packed v1 URI encoder/decoder with CRC32 verification for classic and Killer boards, plus QR code generation and link import.
  - Backup & Restore JSON (`backupSchemeVersion = 3`) with in-memory upgrade of v1 and v2 backups, optional settings inclusion, and auto-backup retention pruning.
- **Screens**
  - Home (variant & difficulty selector, win streak, recently played games, generation progress/cancel/retry).
  - Game (custom Canvas board renderer with Killer cages, notes grid, hint overlays, links, keyboard, toolbar, notes menu, smart hint panel, QR share sheet, completion stats).
  - Statistics (games started/completed/won, win rate, win/best streaks, filterable records leaderboard with Canvas bar chart).
  - Folders, Explore Folder, History, Saved Game Detail, Custom Sudoku Creator, Learn Tutorials (Sudoku & App tabs plus interactive quiz lessons), Backup & Restore, Import Puzzle Link, Import From File, Settings (Appearance, Monet palette & AMOLED dark theme, Gameplay, Assistance, Smart Hint, Other), About, and Onboarding.
- **Testing**
  - Unit and integration tests in `LibreSudokuTests` (linking `LibreSudokuCore`).
  - UI tests in `LibreSudokuUITests` exercising launch, game generation, entry, undo/redo, pause, folders, custom puzzle creation, tutorials, and settings.

## Architecture

- `Sources/LibreSudokuCore`: static iOS library containing all Sudoku engines, rating systems, hint guides, parsers, sharing codec, SQLite3 persistence, settings stores, and ViewModels.
- `Sources/LibreSudokuApp`: SwiftUI application target using `LibreSudokuCore`.
- `Tests/LibreSudokuTests`: XCTest unit and integration suite.
- `UITests/LibreSudokuUITests`: XCUITest UI test suite.

## Building & Testing

Generate the Xcode project with XcodeGen and run tests on an iOS Simulator:

```bash
xcodegen generate
xcodebuild test -project LibreSudoku.xcodeproj -scheme LibreSudoku -destination 'platform=iOS Simulator,name=iPhone 16' CODE_SIGNING_ALLOWED=NO
```

## License

Licensed under `GPL-3.0-only`. See [LICENSE](LICENSE) and [NOTICE](NOTICE) for upstream attribution to `kaajjo/LibreSudoku`.
