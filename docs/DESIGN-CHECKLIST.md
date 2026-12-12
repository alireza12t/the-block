# Design and accessibility checklist

Built from Apple's Human Interface Guidelines and the reviews so far. **Must** = in the build, checked in QA. **If time** = only after the minimum bar works. **Later** = goes in the README's "with more time".

## Apple platform design

| Item | Level | How |
|---|---|---|
| Liquid Glass on controls only (tab bar, toolbar buttons, bid bar, sheets), never on prices, specs or status text | Must | Stock `TabView` with `.badge`, toolbar items for back and sort, `.searchable`, sheets; `.glassEffect` only on the bid bar (buttons only); tab bar hidden on detail |
| SF Symbols for every icon and status, no text glyphs like ● or ⚠ | Must | `Label(_, systemImage:)`, so VoiceOver reads words |
| SF Symbols 7 animations (iOS 26), small and purposeful: checkmark **draws on** when a bid is placed or won; status icon swaps with a **magic replace** (winning to outbid); outbid warning **bounces** once; Live dot **pulses** gently; countdown ring uses **variable draw** to show time left | Must (Alireza asked) | `.symbolEffect(.drawOn)`, `.contentTransition(.symbolEffect(.replace))`, `.symbolEffect(.bounce)`, `.pulse`, variable value. All off or static with Reduce Motion. Draw and Variable Draw need iOS 26; on iOS 18 the symbol just appears |
| Haptics: success on bid placed, warning on outbid, error on a rejected bid | Must | `.sensoryFeedback`, three lines of code |
| App icon in Icon Composer with light, dark and tinted versions | If time | A plain mark is enough. No time spent on art |
| Mac: menu bar commands (Find, Place bid, Reset demo auctions) | Must | `.commands` with ⌘F, Return opens the bid |
| Mac: hover states on rows and buttons | Must | Free with stock buttons and lists |
| iPad: keyboard navigation and the same shortcuts | Must | Same `.keyboardShortcut` code |
| Landscape on iPhone, and iPad Split View or Stage Manager windows | Must, light check | Adaptive layout, one look each in QA |
| Several windows on iPad and Mac | Later | Works by default with `WindowGroup`, not tested deeply |
| Pull to refresh that re-reads times | Later | Times tick on their own |

## Accessibility

| Item | Level | How |
|---|---|---|
| Dynamic Type up to the largest accessibility size, rows stack instead of truncating | Must | `ViewThatFits` or `dynamicTypeSize` check, no fixed heights on text |
| Bold Text | Must | Free with system fonts |
| Increase Contrast | If time | Asset colors with a high-contrast variant. System controls already adapt |
| Reduce Transparency: glass turns solid | Must | Free with system glass. Checked in QA |
| Differentiate Without Color: every state has an icon and a word | Must | Already in the mockups. Check in QA with grayscale on |
| Color-blind safe: pairs differ in lightness and fill style | Must | Token board on the canvas, ratios measured |
| Text contrast 4.5:1, control borders 3:1 | Must | Measured by the reviewer |
| 44 point touch targets | Must | Checked in the mockups, checked again in QA |
| VoiceOver: one label per card ("Live, 12 minutes left, 2023 Ram 1500, current bid 34,000 dollars, reserve not met") | Must | `.accessibilityElement(children: .combine)` plus a custom label |
| VoiceOver: announce outbid and bid placed once, never read the countdown every second | Must | `AccessibilityNotification.Announcement`; countdown label updates only on minute changes |
| Voice Control: buttons have short spoken names ("Bid", "Buy now") | If time | `.accessibilityInputLabels` where the visible label has a price in it |
| Reduce Motion: no ticking animation, no pulsing | Must | Check `accessibilityReduceMotion` |
| VoiceOver: the bid stepper is adjustable (swipe up or down changes the bid by $100) | Must | `.accessibilityAdjustableAction` |
| VoiceOver focus moves to an error or result banner when it appears | Must | `@AccessibilityFocusState` |
| Copy VIN (long press or a button) | If time | `.textSelection(.enabled)` on the VIN |
| Smart Invert leaves photos alone | Must | `.accessibilityIgnoresInvertColors()` on images, one line |
| Captions, audio | n/a | No audio or video in the app |
| Full French app text | Later | Prices and numbers already follow the locale |

## How it gets checked

Phase 3 QA runs each **Must** item on an iPhone SE, a large iPhone, an iPad and the Mac app, with screenshots. Alireza's 15-minute test plan includes the top five: largest text, VoiceOver on a card, dark mode, Reduce Transparency, and the bid flow.
