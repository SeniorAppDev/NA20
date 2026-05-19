# BetRepublic

**BetRepublic** is a Flutter Android app for following football (soccer) — live scores, fixtures, team and player profiles, match deep-dives, news, and smart match alerts. Built around a dark, broadcast-style UI with gold accents, it targets phone-only portrait use and ships in four languages.

| | |
|---|---|
| **Package** | `com.betrepublic` |
| **Display name** | BetRepublic |
| **Version** | 1.0.0+1 |
| **Platform** | Android (min SDK 24) |
| **Orientation** | Portrait only |

---

## Table of contents

- [Overview](#overview)
- [Features](#features)
- [Screens & navigation](#screens--navigation)
- [UI design](#ui-design)
- [Color palette](#color-palette)
- [Localization](#localization)
- [Notifications](#notifications)
- [Tech stack](#tech-stack)
- [Getting started](#getting-started)
- [Building for release](#building-for-release)
- [Project structure](#project-structure)
- [Regenerating assets](#regenerating-assets)

---

## Overview

BetRepublic helps fans stay on top of the competitions they care about. Follow teams, players, and leagues from a broad catalog (top European leagues, domestic cups, UEFA competitions, MLS, and more). The home feed surfaces upcoming and live fixtures; the calendar plans your week; match detail screens pack stats, events, lineups, media, and AI-powered pre-match analysis. Granular notification controls let you choose kick-off, goals, half-time, full-time, and 15-minute reminders — with optional spoiler delay.

Data is aggregated from public sports APIs (primarily ESPN, with supplementary sources where needed). The app does not offer real-money betting; AI predictions are labeled for entertainment only.

---

## Features

### Following & discovery

- **Onboarding** — Welcome flow to follow initial teams and players.
- **Home** — Cards for followed teams and players with live/upcoming/recent fixtures and localized date labels (“Today”, “Tomorrow”, etc.).
- **Search** — Find teams and players across supported leagues; filter by competition.
- **Following management** — Add or remove teams, players, and competitions from Settings.

### Match experience

- **Match detail** — Context-aware tabs:
  - **Upcoming:** AI prediction, team info, media.
  - **Live:** Statistics, live events, teams, media.
  - **Finished:** Statistics, events, lineups, media.
- **AI analysis** (upcoming matches) — Pre-match insights via Anthropic Claude, generated in the user’s selected language (EN / DE / IT / ES).
- **Statistics & events** — Possession, shots, cards, goals, substitutions, and related match events.
- **Lineups** — Starting XI, substitutes, coaches (when available).
- **Media** — Highlights, videos, and news articles tied to the fixture.

### Teams, players & leagues

- **Team detail** — Squad, fixtures, form, standings context.
- **Player detail** — Profile, stats, and career-oriented views.
- **League detail** — Competition standings and fixtures.

### Calendar & news

- **Calendar** — Fixture view with per-match notification toggles.
- **News** — Football news feed.

### Settings & personalization

- **Themes** — Navy (default) and Dark variants with shared gold accent system.
- **Language** — English, German, Italian, Spanish (in-app `Localizer` + `intl` date formatting).
- **Notifications** — Master switch, per-event types (kick-off, goals, half-time, full-time, reminders), team/league/match targeting, optional 30s delay for spoiler avoidance.
- **Live activities** — Configuration surface for live match alerts (platform-dependent capabilities).
- **Legal** — In-app WebViews for Privacy Policy and Terms & Conditions.
- **Reset** — Clear local preferences and following data.

### Platform integrations

- **Firebase** — Core initialization (`firebase_core`, `google-services.json`).
- **OneSignal** — Push infrastructure; single permission prompt coordinated with local notifications.
- **Local notifications** — ESPN polling for live events; localized titles and bodies; custom status-bar icon (`ic_stat_notify` soccer-ball glyph).

---

## Screens & navigation

The app uses a **bottom tab bar** (glass-style, floating above content):

| Tab | Screen | Purpose |
|-----|--------|---------|
| Home | `home_view.dart` | Followed teams/players and fixture cards |
| Calendar | `calendar_view.dart` | Schedule and notification controls |
| News | `news_view.dart` | News articles |
| Settings | `settings_view.dart` | Preferences, following, legal |

**Global header** — App branding and search entry (`search_view.dart`).

**Stack navigation** (pushed routes) — Team detail, player detail, league detail, match detail, onboarding steps, splash.

```
Splash → Onboarding (optional) → MainTabView
                                    ├── Home
                                    ├── Calendar
                                    ├── News
                                    └── Settings
Search / Detail screens ← pushed from Home, Calendar, or Header
```

---

## UI design

### Visual language

BetRepublic uses a **dark, stadium-night aesthetic**: deep navy backgrounds, high-contrast white type, and **gold (`#F9D20E`)** as the primary brand accent — matching the “Bet” wordmark on the splash and launcher icon. The layout feels closer to a sports broadcast app than a flat Material dashboard.

### Layout patterns

- **Full-screen gradients** — Page backgrounds use vertical navy gradients (`ThemeProvider.pageGradient`).
- **Glass surfaces** — Settings and list rows often sit on semi-transparent “glass” cards (`GlassBackground`) with subtle borders.
- **Floating tab bar** — Blurred, rounded bottom navigation with gold indicator for the active tab.
- **Section headers** — Uppercase labels with letter-spacing for stats blocks (e.g. match detail, team screens).
- **Live state** — Red accent (`liveRed`) for live badges and pulse-style emphasis.

### Typography & icons

- **Primary text** — White, bold headings (26px screen titles, condensed section labels).
- **Secondary text** — Cool gray-blue (`textSecondary`) for metadata, timestamps, and subtitles.
- **Icons** — Material Icons in settings; team/league imagery via cached network images; country flags where relevant.
- **Status bar** — Light icons on dark canvas (`statusBarIconBrightness: Brightness.light`).

### Themes

Two user-selectable themes share the same gold accent but differ in surface depth:

| Theme | Character |
|-------|-----------|
| **Navy** (default) | Deep navy base (`#09131F` → `#152439` gradient), blue-tinted header shine |
| **Dark** | Near-black base (`#080D14` → `#0E1927` gradient), slightly flatter surfaces |

### Splash & launcher

- **Launcher icon** — Full “BR.” mark on navy (`assets/images/icon.png`), adaptive background `#0B131E`.
- **Splash (Android &lt; 12)** — Full-bleed photographic splash (`assets/images/splash.jpg`).
- **Splash (Android 12+)** — Centred transparent glyph (`assets/images/icon_android12.png`) on solid navy.

---

## Color palette

Core tokens live in `lib/core/theme/app_colors.dart`.

### Brand & backgrounds

| Token | Hex | Usage |
|-------|-----|--------|
| `gold` / `primary` | `#F9D20E` | Brand accent, CTAs, “Bet” emphasis, active states |
| `primaryDark` | `#F9D006` | Pressed / gradient end for gold controls |
| `deepNavy` | `#09131F` | Primary background, adaptive icon / splash canvas |
| `navy` | `#1C304C` | Surfaces, chips |
| `darkNavy` | `#152439` | Gradient stops, elevated surfaces |
| `midnight` | `#0E1927` | Dark theme surfaces |
| `black` | `#080D14` | Deepest dark-theme base, splash dark mode |
| `pageGradientTop` / `Bottom` | `#0B131E` | Default page background |

### Text

| Token | Hex | Usage |
|-------|-----|--------|
| `textPrimary` | `#FFFFFF` | Headlines, scores, primary labels |
| `textSecondary` | `#9BACBF` | Subtitles, timestamps, secondary labels |
| `textTertiary` | `#354353` | De-emphasized / disabled text |
| `slate` | `#354353` | Borders, muted UI chrome |

### Status & match results

| Token | Hex | Usage |
|-------|-----|--------|
| `success` / `win` | `#4CAF50` | Positive / win indicators |
| `warning` / `draw` | `#FF9800` | Warnings / draw |
| `error` / `loss` / `liveRed` | `#E53935` | Errors, losses, **LIVE** badges |

### Gradients (accents)

| Token | Hex | Usage |
|-------|-----|--------|
| `headerGradientBottom` | `#164D8C` | Header depth / blue shine |
| `blueShineMid` | `#1C64B6` | Header accent bar highlight |
| `goldGradientStart` → `End` | `#FBE46F` → `#F9D006` | Gold button / highlight fills |
| `silverGradientStart` → `End` | `#9BACBF` → `#BDCEE6` | Secondary metallic accents |

### Quick reference (design handoff)

```
Background:     #0B131E  (pages)  ·  #09131F  (deep)
Surfaces:       #152439  ·  #1C304C
Accent:         #F9D20E  (gold)
Text:           #FFFFFF  ·  #9BACBF
Live / alert:   #E53935
```

---

## Localization

Supported languages: **English**, **German**, **Italian**, **Spanish**.

- String catalog: `lib/services/localizer.dart` (`Localizer.instance.t('key')`).
- Dates: `intl` `DateFormat` with locale from `Localizer.instance.lang`.
- AI match predictions: language enforced via Anthropic system prompt in `lib/services/anthropic_service.dart`.
- Push notifications: localized at fire time in `lib/services/match_notification_service.dart` (`push.*` keys).

Language is persisted in `SharedPreferences` and applied on cold start from `main.dart`.

---

## Notifications

| Layer | Role |
|-------|------|
| **OneSignal** | Remote push infrastructure; permission requested once from `MainTabView` |
| **flutter_local_notifications** | Local alerts for live match events (goals, HT, FT, kick-off, reminders) |
| **MatchNotificationService** | Polls ESPN every 30s for followed teams/leagues/matches |

**Android small icon:** `@drawable/ic_stat_notify` (monochrome soccer-ball vector).  
**Channels:** `match_reminders`, `match_events`.

---

## Tech stack

| Area | Packages / services |
|------|---------------------|
| Framework | Flutter 3.x, Dart ≥ 3.10 |
| State | `provider` |
| Storage | `shared_preferences` |
| Networking | `http`, `cupertino_http` |
| Images | `cached_network_image`, `flutter_svg` |
| Web content | `flutter_inappwebview` |
| Video | `video_player` |
| i18n | Custom `Localizer`, `flutter_localizations`, `intl` |
| Notifications | `flutter_local_notifications`, `onesignal_flutter`, `permission_handler`, `timezone` |
| Backend hooks | `firebase_core` |
| AI | Anthropic Messages API (`anthropic_service.dart`) |
| Data | ESPN API (`espn_api_service.dart`), plus auxiliary services |

---

## Getting started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (compatible with SDK `>=3.10.0 <4.0.0`)
- Android Studio (or Android SDK + command-line tools)
- JDK 17+ (Android Studio’s bundled JBR works)
- A physical device or emulator running **Android 7.0+** (API 24+)

### Install & run

```bash
# Clone / open the project, then from the repo root:
flutter pub get

# Debug on a connected device or emulator
flutter run

# Or build a debug APK
flutter build apk --debug
```

### Firebase & push (optional for local dev)

1. Place `google-services.json` in `android/app/`.
2. OneSignal is initialized in `lib/main.dart` — use your own app ID for a fork.

### First launch flow

1. Splash screen  
2. Onboarding (follow teams / players) if not completed  
3. Main tabs — notification permission may be requested once on first entry  

---

## Building for release

Release signing is configured when `android/key.properties` exists (generated by the project’s `android-keygen.sh` helper). Password is stored in `_androidpass` at the project root (private repo).

```bash
flutter clean
flutter pub get
flutter build appbundle --release
# Output: build/app/outputs/bundle/release/app-release.aab
```

For a release APK:

```bash
flutter build apk --release
```

**Play Console checklist**

- Upload `feature-graphic.png` (1024×500) from the project root.
- Under **Device categories**, enable **Phone** only (manifest already opts out of TV / Auto; Wear OS is excluded by omitting the watch feature).

---

## Project structure

```
lib/
├── main.dart                 # App entry, Firebase, OneSignal, orientation lock
├── core/theme/               # AppColors, AppTheme, ThemeProvider
├── models/                   # Game, Team, Player, SportLeague, …
├── screens/                  # UI (home, calendar, match/team/player detail, settings, …)
├── services/                 # API clients, Localizer, notifications, storage, AI
└── widgets/                  # Shared UI (header, glass cards, cached images, …)

android/
├── app/
│   ├── build.gradle.kts      # applicationId com.betrepublic, release signing
│   └── src/main/
│       ├── AndroidManifest.xml
│       ├── kotlin/com/betrepublic/MainActivity.kt
│       └── res/              # Icons, splash, ic_stat_notify
└── key.properties            # Release keystore config (if generated)

assets/images/                # icon.png, icon_android12.png, splash.jpg
keys/                         # upload-keystore.jks (release)
```

---

## Regenerating assets

After changing launcher or splash source images:

```bash
# Launcher icons (from assets/images/icon.png)
dart run flutter_launcher_icons

# Native splash (legacy + Android 12+)
dart run flutter_native_splash:create
```

Configuration blocks are in `pubspec.yaml` under `flutter_launcher_icons` and `flutter_native_splash`.

---

## License & data

Third-party sports data is subject to the respective providers’ terms. AI-generated match commentary is for **entertainment only** and should not be treated as betting advice.

For privacy and terms, see the in-app links to [betrepublicapp.com](https://betrepublicapp.com).
