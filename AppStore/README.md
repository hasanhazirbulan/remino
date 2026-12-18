# App Store Connect listing

Text for each localization is in `metadata/<locale>/`, one file per App Store Connect field. Screenshots are in `screenshots/<device>-<locale>/`, numbered in display order.

| Field | Limit | Files |
| --- | --- | --- |
| Name | 30 | `name.txt` |
| Subtitle | 30 | `subtitle.txt` |
| Promotional text | 170 | `promotional_text.txt` |
| Description | 4,000 | `description.txt` |
| Keywords | 100, comma-separated | `keywords.txt` |
| Privacy Policy URL | | `privacy_url.txt` |
| Support URL | | `support_url.txt` |
| Marketing URL | optional | `marketing_url.txt` |

The name must be unique on the App Store. If App Store Connect rejects the Turkish name, use the English name for both.

## App information

| Setting | Value |
| --- | --- |
| Bundle ID | `com.hasanovic.recall` (internal; the app is called Remino to users) |
| SKU | `remino-ios` |
| Primary category | Productivity |
| Secondary category | Utilities |
| Age rating | 4+ (answer “None” to every content question) |
| Copyright | 2026 Hasan Hazırbulan |
| Price | Free, or a price tier of your choice |
| Encryption | Uses no non-exempt encryption (already declared in Info.plist) |

## App Privacy

Choose **Data Not Collected**. The app has no networking code, analytics, ads, or third-party SDKs. iCloud sync stores data in the user’s own private CloudKit database, which the developer cannot access, so it does not count as collection.

## Screenshots

| Device | Size | Folder |
| --- | --- | --- |
| iPhone 6.9" | 1320 × 2868 | `screenshots/iphone-en`, `screenshots/iphone-tr` |
| iPad 13" | 2064 × 2752 | `screenshots/ipad-en`, `screenshots/ipad-tr` |

Order: 1 library, 2 search inside an image, 3 memory detail, 4 welcome screen. App Store Connect scales them down for smaller devices.

## Notes for App Review

> Remino has no sign-in. To try it, tap + on the Library screen and choose Take Photo, Scan Document, or Choose Photos; images with printed text (a receipt or a page) show text recognition best. Then open the Search tab and search for a word printed in the image.
>
> iCloud sync is optional and uses the reviewer’s own iCloud account. Smart search suggestions appear only on devices with Apple Intelligence enabled, and only when a search finds no direct match. All processing happens on the device.

## Before you submit

1. In CloudKit Console, deploy the development schema to Production after creating a few memories on a real device.
2. Increase the build number (`CURRENT_PROJECT_VERSION`) for every upload.
