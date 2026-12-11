# Prisva UX/UI audit and redesign brief

## Executive verdict

Prisva already has a strong streaming-app foundation. Keep the four primary tabs, the Home `All / Movies / Series / Anime` switcher, the 2:3 poster cards, and both light and dark themes. Improve the dock's gesture affordance, protect Home controls from overlay collisions, and make each secondary screen lead with its most common task.

This is a source-backed design review, not a claim that every screen was visually inspected on a phone. The PNGs in `assets/media/` are promotional mockups, and this environment has no configured Android device or emulator.

## What is already implemented

- The root shell uses four state-preserving destinations: Home, Discover, Library, and Downloads. Search is a separate shortcut, while notifications and profile/settings are contextual routes.
- The Home hero already owns the `All`, `Movies`, `Series`, and `Anime` filter. Adding those modes as more bottom tabs would duplicate navigation and crowd the dock.
- Glass is real: `GlassSurface` and `GlassContainer` apply `BackdropFilter`, translucent fills, and rim highlights. The implementation also has a reduce-transparency/high-contrast fallback.
- Cards already use media-shaped artwork: 2:3 posters and 16:9 Continue Watching cards. Browse and Library grids adapt their column count to viewport width.
- Motion already exists in the hero carousel, dock selection, card press state, theme transitions, and route transitions. The opportunity is consistency and clarity, not adding motion everywhere.
- The dock already shrinks on downward content scroll and restores by tap. It did not expose a drag gesture; the redesign adds upward drag-to-expand and downward drag-to-collapse.
- On compact Home layouts, the lower hero layer could intercept taps on the category chips. The layer order and a Home mode-selection test now protect those top controls.

## Navigation decision

Keep the current four destinations. They represent the app's everyday destinations well:

1. **Home** — personalized, mixed-media discovery.
2. **Discover** — explicit catalog browsing and filters.
3. **Library** — personal watch status and history.
4. **Downloads** — offline queue and device files.

Keep Search as a prominent utility button beside the dock. Keep Notifications accessible from the Home header and profile/settings accessible from the profile control. Do not turn every feature into a tab: details, people, collections, account sync, and settings are contextual destinations.

The collapsed dock remains compact, but now has a visible grip and vertical drag support. A tap or upward drag restores it; downward drag collapses it. Page scrolling still minimizes the dock on downward movement and restores it on upward movement.

## Prioritized screen review

### Home

**Keep:** the top category switcher, full-bleed featured artwork, notification/profile access, curated swimlanes, Continue Watching, and `See All` links.

**Improve:** keep the top controls above the lower hero content in paint order. Reduce the hero's share of the viewport from 56% to 50% (bounded to 380–470 dp) so the first catalog rail appears sooner without sacrificing the featured-artwork moment. On compact widths, preserve one unmistakable primary action and avoid letting wrapped buttons cover category controls.

**Why:** Home is where browsing and navigation compete for the same first viewport. The category row must be visible and tappable before the user scrolls.

### Discover / Browse

**Keep:** the responsive poster grid, sort choices, search-within-category, and genre/language/decade/season filters.

**Improve next:** make active filters and sort state easy to scan and clear; preserve the browse query when opening a title and returning. Keep filter controls compact and separate from the poster grid.

**Why:** the existing screen already offers substantial filtering. A clear applied-filter summary is more useful than adding more filter chips.

### Universal Search

**Keep:** one search surface for catalog titles and local files, recent searches, type filters, and genre/mood discovery.

**Improve next:** make the query and selected content type persistent while navigating into a result; visually distinguish local-file results from catalog results. Keep the search field the strongest control and let the bento artwork remain secondary.

**Why:** one search entry point already spans several content sources. Result provenance and return-to-query behavior matter more than extra search modes.

### Movie, series, and anime detail

**Keep:** one adaptive detail screen, release-date-aware actions, episode lists, season selection, watch order, cast, and recommendations.

**Improve next:** keep one dominant action (`Play`, `Notify Me`, or `View Details`) visible and make secondary actions visually quieter. Keep movie/series metadata distinct from anime episode and SUB/DUB controls. Preserve the current back path and release guard.

**Why:** users arrive here to decide whether to watch, save, or get an alert. Dense metadata should not compete with that decision.

### Collections, people, anime characters, and voice actors

**Keep:** dedicated profiles and filmography/related-title routes.

**Improve next:** reuse the same back control, artwork proportions, title hierarchy, and loading/error patterns as media detail. Make related-title cards open the same detail flow.

**Why:** these are useful deep-dive destinations, but they should feel like one product rather than separate mini-apps.

### Library

**Keep:** Watching, Planning, Completed, and History plus the All/Movies/Series/Anime filter.

**Improve next:** emphasize the selected status and progress/resume action; keep media-type filtering visually subordinate. Give empty states a clear next action into Discover or Search.

**Why:** the Library has two filter dimensions. The status is the primary one; the media type is a refinement.

### Downloads and device files

**Keep:** separate Downloads and Device Files modes, download queue states, local artwork matching, and direct playback.

**Improve next:** lead with active/paused/failed transfer state and available storage; place maintenance preferences such as auto-delete below the main queue. Keep local files recognizable as device content.

**Why:** active transfers and playback are frequent tasks; storage and cleanup are supporting controls.

### Notifications

**Keep:** unread count, release/upcoming categories, mark-all-read, and watch/trailer actions.

**Improve next:** retain clear unread/read grouping and show the title plus release timing before secondary actions. Keep notification settings reachable without making the inbox feel like a settings page.

**Why:** a release alert is useful only when the title, timing, and next action are immediately clear.

### Player

**Keep:** the dark-locked playback HUD, large central transport controls, playback gestures, subtitles/audio, and advanced side panels.

**Improve next:** keep play/pause, seek, and exit obvious; hide infrequent controls behind the existing side panels. Avoid layering decorative blur over the video itself. Respect reduced motion and provide clear feedback for gesture changes.

**Why:** playback is a focused task. The screen should remain legible over both bright and dark frames.

### Settings, sources, account, and onboarding

**Keep:** separate settings pages for appearance, player, privacy/storage, sources, metadata, and account sync.

**Improve next:** group everyday preferences first and advanced source/API diagnostics later. Explain the BYO-source/metadata-key setup at the point where it is needed. Keep future backend connection and authentication under Account/Settings, not in the primary navigation.

**Why:** Prisva has powerful setup options. Progressive disclosure keeps first-run and everyday use understandable without removing advanced controls.

## Artwork, card size, glass, and motion

- **Home rails:** keep poster cards large enough for readable titles and a clear horizontal-scroll cue. The current responsive sizing targets roughly 2.4–2.8 posters on common phone widths; verify on real-device captures before resizing again.
- **Browse grids:** keep the two-column phone layout and wider three-/four-column layouts. Do not shrink phone posters merely to show more items.
- **Continue Watching:** retain the 16:9 image ratio and progress bar; make resume intent clear.
- **Glass:** reserve blur and specular rims for floating navigation, chips, and sheets. Keep dense content surfaces calmer and opaque. Blur needs changing imagery underneath to be perceptible; adding blur to every card would reduce clarity and cost scrolling performance.
- **Motion:** preserve short easing and existing reduced-motion checks. Do not animate every card or auto-advance content while the user is interacting.
- **Themes:** maintain equal light/dark support and all four accent moods. Validate contrast in both themes and with reduce-transparency enabled.

## Reference comparison

| Reference | Useful lesson | Boundary |
| --- | --- | --- |
| [Sozo](https://github.com/professorDeveloper/sozo) | Its README screenshots show a clear full-artwork Home hero, titled poster rails, a dedicated detail hierarchy, and a visible search path. | Its five-item navigation includes Shorts and Profile; Prisva's four current destinations differ. Use the hierarchy, not its tab inventory or assets. |
| [MovieSwiftUI](https://github.com/Dimillian/MovieSwiftUI) | Its iPhone promo separates searchable lists, filters, and a detail view with metadata and watchlist actions. | The screenshot is an older demo, not a current premium visual benchmark. Borrow native hierarchy, not its dated styling. |
| [Seerr](https://github.com/seerr-team/seerr) | Its mobile-friendly media-request focus favors visible availability/request status and simple next actions. | Seerr is a web request manager, not a streaming player or native mobile app. |
| [Seanime](https://github.com/5rahim/seanime) | Its README groups anime, library, offline, and playback capabilities across clients. | It is a broader media-server ecosystem; do not move extension/server complexity onto Prisva's Home. |
| [Plotwist](https://github.com/plotwist-app/plotwist) | Its cross-format focus is a useful reminder to keep movie, series, and anime discovery in one product. | The repository describes itself as in development; treat it as a product-scope reference, not proof of finished interaction quality. |

These are references for general product patterns. This document does not reproduce their artwork or source code.

## Implementation delivered in this pass

- Added upward drag-to-expand and downward drag-to-collapse on the dock; tap-to-restore and scroll-based minimization remain.
- Added a small grip to communicate the collapsed dock's drag affordance.
- Kept the Home category control above the lower hero overlay so it remains tappable on compact screens.
- Reduced the Home hero sizing to 50% of viewport height, bounded to 380–470 dp.
- Added focused dock gesture tests and strengthened the Home test to assert the selected category.

## Copy-ready redesign prompt

```text
Act as a senior mobile product designer and Flutter engineer. Improve Prisva in
D:\now\prisva_app into a polished, cinematic media-discovery and playback app.
Use the existing Flutter/Riverpod/GoRouter architecture and design tokens.

Preserve the current features, routes, metadata/source/player behavior, local
library, downloads, account flows, and backend contracts. Do not add fake
content providers, rewrite data layers, remove features, or copy another app's
assets or exact layout. Keep light and dark themes equally polished and retain
the four accent moods.

Keep four primary tabs (Home, Discover, Library, Downloads), a separate Search
utility, and contextual notifications/profile/settings. Keep All/Movies/Series/
Anime as Home content modes. Make the collapsed dock discoverable and usable by
tap and vertical drag. Lead Home with artwork but reveal its first content rail
earlier. Keep posters at 2:3 and Continue Watching at 16:9 unless real-device
captures show a concrete sizing problem.

Review Home, Browse, Search, movie/series/anime details, collections/people,
Library, Downloads/device files, Notifications, Player, Settings/Sources/
Account, and onboarding. For each, simplify hierarchy around its primary task,
keep state when navigating back, and use glass only on floating chrome. Preserve
accessibility, contrast, safe areas, responsive layouts, reduced-motion support,
and touch targets.

Before editing, list the screens and source files that justify each change.
Implement in small coherent changes. Add focused widget tests for new behavior.
Run flutter analyze and the narrowest relevant Flutter tests. Review screenshots
from an actual device/emulator in both themes before claiming visual polish; if
no device capture is available, state that limitation explicitly.
```

## Validation and visual-review boundary

The dock gesture tests, Home/Browse tests, responsive overflow tests, and `flutter analyze` are the relevant automated checks. The current environment has no Android emulator/device. The repository showcase images are not runtime captures, so a human visual review of the running Prisva app remains unverified.

## Source links

- [Sozo Home screenshot](https://raw.githubusercontent.com/professorDeveloper/sozo/master/docs/images/screen1.png)
- [Sozo detail screenshot](https://raw.githubusercontent.com/professorDeveloper/sozo/master/docs/images/screen2.png)
- [Sozo person screenshot](https://raw.githubusercontent.com/professorDeveloper/sozo/master/docs/images/screen4.png)
- [MovieSwiftUI promo image](https://raw.githubusercontent.com/Dimillian/MovieSwiftUI/master/images/MovieSwiftUI_promo_new.png)
- [Seerr README](https://raw.githubusercontent.com/seerr-team/seerr/develop/README.md)
- [Seanime README](https://raw.githubusercontent.com/5rahim/seanime/main/README.md)
- [Plotwist README](https://raw.githubusercontent.com/plotwist-app/plotwist/main/README.md)
