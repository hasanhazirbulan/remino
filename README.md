<p align="center">
  <img src="docs/media/icon.png" width="112" alt="Remino app icon">
</p>

<h1 align="center">Remino</h1>

<p align="center"><strong>A searchable visual memory for iPhone and iPad.</strong></p>

Remino gives receipts, notes, travel plans, and documents a home outside the camera roll. Save an image today and find it later by the words printed on it, even if you forgot what you named it.

## Demo

<p align="center">
  <img src="docs/media/demo.gif" width="760" alt="Remino demo showing the sample library, a search for spinach, and the matching café receipt">
</p>

The demo uses the built-in sample library. Searching for **spinach** finds **Corner Café Receipt** through its recognized text.

[Library](docs/media/01-library.png) · [Search results](docs/media/02-search.png) · [Receipt detail](docs/media/03-detail.png)

## Features

| Feature | How it works |
| --- | --- |
| Capture and import | Choose up to ten images from Photos, take a photo, or scan a multipage document. Each scanned page becomes a memory. |
| Organize automatically | Vision recognizes text and suggests image labels. Local rules use those signals to assign a collection. |
| Refine your library | Edit a memory’s title, description, tags, and collection. Favorite frequently used items or delete them from the library. |
| Search inside images | Remino ranks matches across titles, metadata, and recognized text. Search supports word prefixes and ignores case and diacritics. |
| Share and export | Share a memory’s image from its detail screen, or export the whole library from Settings as a folder with every image and a `memories.json` index. |
| English and Turkish | The interface is localized in English and Turkish. Search folds Turkish letters, strips common Turkish suffixes, and maps Turkish words to English labels, so “faturalarım” finds a receipt that says “FATURA” and “kahve” finds one tagged “coffee”. |
| Expand difficult queries | When direct search returns no results, the on-device language model can suggest alternative phrases on supported devices. |

## Architecture

```mermaid
flowchart LR
    A["SwiftUI screens"] --> B["LibraryViewModel"]
    B --> C["VisionImageAnalyzer"]
    C --> D["Image I/O and Vision"]
    C --> E["MemoryClassifier"]
    B --> F["SwiftData · RecallStore"]
    A --> G["MemorySearch"]
    A --> H["OnDeviceQueryExpander"]
    H --> I["Foundation Models"]
    H --> G
    F --> A
```

`LibraryViewModel` coordinates imports and saves, edits, favorites, and deletions. `VisionImageAnalyzer` normalizes orientation, creates a JPEG up to 3,200 pixels on its longest edge and a thumbnail, and extracts text and image labels. `RecallStore` configures SwiftData, and the `Memory` model uses external storage for image data. Search keeps a token index that is rebuilt off the main actor only when memories change, and ranks each query in the background. `MemoryImages` decodes thumbnails and detail images off the main actor at their display size and caches them. Each shipped model shape is frozen as a `VersionedSchema` in `RecallMigration.swift`, and `RecallMigrationPlan` upgrades older stores. Change the model only by adding a new schema version and migration stage.

```mermaid
flowchart TD
    Q["Search query"] --> R["Rank local records"]
    R --> S{"Any direct matches?"}
    S -->|Yes| T["Show ranked results"]
    S -->|No| U{"On-device model ready for this language?"}
    U -->|Yes| V["Generate alternative phrases"]
    V --> W["Rank local records again"]
    W --> X["Show matches or empty state"]
    U -->|No| X
```

## Privacy

The published [Privacy Policy](https://hasanhazirbulan.github.io/remino/privacy/) ([Türkçe](https://hasanhazirbulan.github.io/remino/tr/gizlilik/)) and [Support](https://hasanhazirbulan.github.io/remino/support/) ([Türkçe](https://hasanhazirbulan.github.io/remino/tr/destek/)) pages are built from the [`docs`](docs/) folder with GitHub Pages.


Remino stores its library in the app sandbox. When the device is signed in to iCloud, SwiftData syncs the library through the user’s private CloudKit database; otherwise it stays local. Image analysis and search run on-device. The app has no account system, analytics, or application backend. The system Photos picker may fetch a selected iCloud Photos asset, and standard iOS device backup settings apply.

## Run locally

The Xcode project, targets, and source folders keep the original internal name `Recall`; only user-facing text uses Remino.


1. Open `Recall.xcodeproj` in Xcode with an iOS 26 or newer SDK. The app deployment target is iOS 17.5.
2. Select the shared **Recall** scheme and an iPhone or iPad destination, then choose **Product → Run**.
3. Complete onboarding and select **Add Memory → Choose Photos**. Camera capture and document scanning require supported hardware and camera permission.

To open the demo library, add `--seed-library` under **Product → Scheme → Edit Scheme → Run → Arguments** in a Debug build. The samples are loaded into an in-memory store.

Choose **Product → Test** to run the Swift Testing and UI automation suites. They cover English and Turkish classification, OCR, and search, the Turkish interface, ranking, persistence, schema migration, CloudKit model compatibility, import failures, onboarding, search, editing, favorites, and deletion.

## Source layout

| Path | Responsibility |
| --- | --- |
| [Recall](Recall/) | App entry point, SwiftUI views, persistence, image analysis, and search |
| [RecallTests](RecallTests/) | Unit tests for analysis, search, and library operations |
| [RecallUITests](RecallUITests/) | End-to-end UI flows with isolated sample data |

## License

Copyright © 2024–2026 Hasan Hazırbulan. All rights reserved. The source is public to read; see [LICENSE](LICENSE) before reusing any part of it.
