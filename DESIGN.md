---
version: 2
name: TagAlong — Cal Stamp Neobrutalist
platform: Flutter (iOS, Android, web)
colors:
  background: "#F2EDE1"
  surface: "#FFFFFF"
  on-surface: "#0A1230"
  on-surface-variant: "#545B70"
  border: "#0A1230"
  shadow: "#0A1230"
  divider: "#E3E1DA"
  primary: "#FDB515"
  on-primary: "#0A1230"
  primary-pressed: "#E09C00"
  secondary: "#0A1A40"
  on-secondary: "#FFFFFF"
  on-secondary-muted: "#B9C2DA"
  secondary-track: "#26375F"
  accent: "#3B7EA1"
  avatar-fill: "#E6EAF3"
  map-land: "#ECE8DC"
  map-road: "#FFFFFF"
  map-water: "#C7DDF0"
  success: "#16994A"
  error: "#CC2121"
  cat-food: "#E4572E"
  on-cat-food: "#0A1230"
  cat-errands: "#336F8E"
  on-cat-errands: "#FFFFFF"
  cat-trips: "#4C9A5B"
  on-cat-trips: "#0A1230"
  cat-study: "#FDB515"
  on-cat-study: "#0A1230"
  cat-active: "#7A4FD0"
  on-cat-active: "#FFFFFF"
  cat-social: "#B8407A"
  on-cat-social: "#FFFFFF"
  cat-events: "#2A9D9A"
  on-cat-events: "#0A1230"
  cat-other: "#9CA3AF"
  on-cat-other: "#0A1230"
typography:
  display-md:   { fontFamily: Fraunces, fontSize: 30, fontWeight: 700, lineHeight: 36, letterSpacing: -0.01em }
  headline-lg:  { fontFamily: Fraunces, fontSize: 24, fontWeight: 700, lineHeight: 28, letterSpacing: -0.005em }
  headline-md:  { fontFamily: Fraunces, fontSize: 20, fontWeight: 700, lineHeight: 24 }
  headline-sm:  { fontFamily: Fraunces, fontSize: 18, fontWeight: 700, lineHeight: 22 }
  card-numeral: { fontFamily: Fraunces, fontSize: 18, fontWeight: 700, lineHeight: 20 }
  flourish:     { fontFamily: Fraunces, fontStyle: italic, fontWeight: 400 }
  body-md:      { fontFamily: Inter, fontSize: 14, fontWeight: 500, lineHeight: 20 }
  body-sm:      { fontFamily: Inter, fontSize: 12, fontWeight: 400, lineHeight: 16 }
  body-italic:  { fontFamily: Fraunces, fontSize: 12, fontStyle: italic, fontWeight: 400, lineHeight: 16 }
  label-md:     { fontFamily: Inter, fontSize: 12, fontWeight: 700, lineHeight: 16, letterSpacing: 0.06em, textTransform: uppercase }
  label-sm:     { fontFamily: Inter, fontSize: 10, fontWeight: 700, lineHeight: 12, letterSpacing: 0.08em, textTransform: uppercase }
  tab-label:    { fontFamily: Inter, fontSize: 10, fontWeight: 700, lineHeight: 12, letterSpacing: 0.08em, textTransform: uppercase }
rounded:
  sm: 8
  md: 12
  lg: 16
  xl: 20
  full: 9999
spacing:
  xs: 4
  sm: 8
  md: 12
  lg: 16
  xl: 24
  2xl: 32
  gutter: 24
  card-padding: 16
  section-gap: 32
borders:
  width: 2
  color: "{colors.border}"
shadows:
  hard-sm: { offset: [2, 2], blur: 0, spread: 0, color: "{colors.shadow}" }
  hard-md: { offset: [4, 4], blur: 0, spread: 0, color: "{colors.shadow}" }
  tab-bar-glow: { offset: [0, -2], blur: 10, color: "rgba(0,0,0,0.05)" }
icons:
  set: phosphor
  flutter_package: phosphor_flutter
  default_variant: regular
  active_variant: fill
  default_size: 24
components:
  card:              { bg: surface, text: on-surface, border: 2, rounded: lg, padding: 16, shadow: hard-md }
  card-compact:      { bg: surface, text: on-surface, border: 2, rounded: md, padding: 12, shadow: hard-sm }
  card-highlight:    { bg: secondary, text: on-secondary, border: 2, rounded: xl, padding: "18 20", shadow: hard-md, texture: dot-grid }
  button-primary:    { bg: primary, text: on-primary, border: 2, typography: label-md, rounded: md, height: 48, paddingX: 20, shadow: hard-md, pressedBg: primary-pressed }
  button-secondary:  { bg: surface, text: on-surface, border: 2, typography: label-md, rounded: md, height: 44, paddingX: 20, shadow: hard-sm }
  button-danger:     { bg: surface, text: error, border: 2, typography: label-md, rounded: md, height: 44, shadow: hard-sm }
  button-small:      { height: 36, rounded: 10, typography: label-md, shadow: hard-sm }
  button-icon:       { bg: surface, border: 2, rounded: md, size: 44, iconSize: 22, shadow: hard-sm }
  button-post:       { bg: primary, icon: on-primary, border: 2, rounded: lg, size: 52, iconSize: 28, shadow: hard-md }
  input-text:        { bg: surface, text: on-surface, border: 2, typography: body-md, rounded: md, height: 48, paddingX: 16, shadow: hard-sm, focusBorder: secondary }
  field-label:       { typography: label-sm, color: on-surface-variant }
  chip:              { bg: surface, text: on-surface, border: 2, typography: label-md, rounded: full, padding: "8 14", shadow: hard-sm }
  chip-active:       { bg: secondary, text: on-secondary, border: 2, typography: label-md, rounded: full, padding: "8 14", shadow: hard-sm }
  chip-category:          { bg: surface, text: on-surface, border: 2, dot: "8px cat-<name>", rounded: full, shadow: hard-sm }
  chip-category-active:   { bg: cat-<name>, text: on-cat-<name>, border: 2, leadingIcon: check, rounded: full, shadow: hard-sm }
  category-tag:      { bg: surface, text: on-surface, border: 2, typography: label-sm, dot: "8px cat-<name>", rounded: full, padding: "3 10", shadow: none }
  segmented-tabs:    { bg: surface, border: 2, rounded: md, padding: 4, shadow: hard-sm, activeBg: secondary, activeText: on-secondary, inactiveText: on-surface-variant }
  avatar:            { bg: avatar-fill, text: on-surface, border: 2, rounded: md, size: 52, shadow: none }
  avatar-stack:      { size: 28, rounded: sm, overlap: -6 }
  avatar-circle-sm:  { bg: primary, text: on-primary, border: 2, rounded: full, size: 44, shadow: hard-sm }
  list-row:          { bg: surface, border: 2, rounded: lg, padding: 12, gap: 14, shadow: hard-md }
  progress-bar:      { track: secondary-track, fill: primary, height: 8, rounded: full }
  top-app-bar:       { bg: background, text: on-surface, borderBottom: 2, paddingX: 24, shadow: none }
  tab-bar:           { bg: surface, borderTop: 2, shadow: tab-bar-glow }
  tab-item-active:   { bg: secondary, icon: on-secondary (fill variant), rounded: md, size: 44, shadow: hard-sm, label: on-surface }
  tab-item-inactive: { bg: transparent, icon: on-surface-variant (regular variant), size: 44, label: on-surface-variant }
---

# TagAlong — Cal Stamp Neobrutalist

## Overview

TagAlong is a Berkeley app for posting and joining outings. The look is **neobrutalist on warm paper**: a cream background, white cards with thick dark-navy outlines, and solid offset shadows that make every card look like a sticker pressed onto paper. There is no blur, no transparency and no gradient. Depth comes only from the offset shadow.

The colors come from Berkeley: **deep navy** for structure and emphasis, **California Gold** for the main action. The serif headings (Fraunces, with an italic word) give it an editorial, slightly playful voice. Inter handles all functional text.

This file replaces DESIGN.md v1 (Cream Neobrutalist). The layout, shapes and type are the same. The colors are new, and a few rules were added: category-colored filters, dark text on gold, accessible muted text, and the active tab pill.

## Colors

The palette has four layers. Keep each one in its lane.

**Chrome (on every screen):** `background` (#F2EDE1) is the screen background only. `surface` (#FFFFFF) is for cards, inputs, chips and bars, never a full-screen background. `on-surface` (#0A1230) is the main text color and also the **border and shadow color** for every component. `on-surface-variant` (#545B70) is the only secondary text color. It passes 4.5:1 on both white and cream. `divider` (#E3E1DA) is only for dashed dividers inside cards.

**Brand:**
- `primary` (California Gold #FDB515) is for the single main action on a screen (Join, Post, Save), the Post tab button, progress fill and the header avatar. **Text and icons on gold are always `on-primary` (dark navy), never white.** White on gold fails contrast.
- `secondary` (deep navy #0A1A40) is for the highlight card, the active tab pill, the active segmented tab and active time chips. Text on it is `on-secondary` (white), and quieter text is `on-secondary-muted`.
- `accent` (#3B7EA1) is for links and small informational icons only. Never put text on an accent background.

**Categories (`cat-*`):** one color per outing category: Food, Errands, Trips, Study, Active, Social, Events, Other. Use them only to tell categories apart. They appear as an 8px dot in tags and chips, and as the full fill of a **selected** category filter. Each has a matching `on-cat-*` text color that passes 4.5:1. Always pair them.

**Hard rules:**
- Borders are always 2px `border` (#0A1230). No hairlines, no colored borders, no other widths.
- Shadows are always solid `shadow` (#0A1230), offset down and right, with zero blur.
- The cream `background` never appears inside a card.
- Only one loud surface per screen: one highlight card, or one gold primary button as the hero. Don't stack several.

## Typography

Two typefaces:

- **Fraunces** (serif, from `google_fonts`) for every heading, card title, person name, and any number that should carry weight (stats, "4 of 6", "2 spots left" in the action bar). It is always bold 700, except the **italic flourish**: the last word of a screen title or highlight-card title is Fraunces italic 400. Examples: "What's *happening*", "Boba run on *Telegraph*", "Who's *going*", "Boba run *tonight*".
- **Inter** for all functional text: body, captions, buttons, chips, tags, field labels, tab labels.

Labels (buttons, chips, tags, field labels, metadata kickers, tab labels) are **uppercase Inter 700 with 0.06–0.08em letter spacing**. That spaced-out uppercase "stamp" is part of the look, so don't render labels in sentence case.

Weights: Fraunces is bold or italic-regular, nothing in between. Inter is 700 for labels, 500 for body, 400 only for quiet supporting text.

Codes and IDs (invite codes like `K7PQ2X`) use Inter 700 with wide 0.12em spacing, not Fraunces.

## Spacing & Layout

The spacing is balanced to airy:
- 24px side margins on every screen
- 16px padding inside cards
- 32px between major sections, 14–16px between stacked cards

Design phone-first at 390 wide. The website fills whatever window it is in, in steps: under 360px the phone layout exactly as it is at 360px, scaled down to fit (so type and spacing shrink together and nothing is truncated); the phone layout from 360px to 640px; from 640px a strip of icons in place of the bottom tab bar, with cards in a grid; two columns per page from about 840px; the map beside the feed from about 940px; the full side menu from 1180px. Short windows scroll. The phone app never does this: on a tablet it stays a centered column up to 600px wide.

Typical screen order:
1. Top bar with a bottom border, on the cream background
2. Segmented tabs or a search field
3. Horizontal chip rows
4. One highlight card (not on the feed: there every outing is a plain card)
5. A stack of bordered cards
6. The bottom tab bar

## Elevation & Depth

There is one depth effect, in three sizes:

- **hard-sm (2px offset):** chips, inputs, icon buttons, small buttons, the active tab pill, compact cards.
- **hard-md (4px offset):** cards, list rows, the highlight card, primary buttons, the Post button.
- **No shadow:** backgrounds, category tags, avatars inside rows, progress bars, dividers.

**Pressed state:** every tappable bordered element moves 2px down and right and its shadow drops to zero (or to the next smaller size). This "stamp pressed into paper" feel is the interaction style. Animate it over about 80ms.

The **only** blurred shadow allowed is the tab bar's soft upward glow.

## Shapes

Rounded rectangles on a tight scale:
- 12px for inputs, icon buttons and small cards
- 16px for cards, list rows and the Post button
- 20px for the highlight card
- Fully round for chips, tags, progress bars, status dots and the header avatar

Avatars inside content are **rounded squares** (12px, or 8px when small), never circles. Circles are only for status dots and the single header avatar.

## Components

### Card
White, 2px navy border, 16px corners, 16px padding, hard-md shadow. Title in Fraunces 18 bold. Metadata row in `on-surface-variant`. Use a dashed `divider` line before the footer.

### Outing card
- **Top row:** category tag on the left; time on the right ("Tonight · 6:30 PM", body-sm, muted).
- **Title:** Fraunces 18.
- **Place row:** a pin icon plus "Place · 0.6 mi".
- **Footer, after a dashed divider:**
  - an avatar stack (28px rounded squares overlapping by 6px)
  - "Maya + 1 going"
  - on the right, `2 SPOTS LEFT` and the cost (`FREE` or `~$6`), both label-sm.
- **Under the mouse** (laptops): the card turns navy with white text, so it is clear which one a click opens. It is white again when the mouse leaves.

### Highlight card (the loud surface)
Navy fill, white text, 20px corners, hard-md shadow, at most one per screen. A faint grid of white 2px dots fills the top-right 128×128 corner at 20% opacity, like printer's halftone.

Contents, top to bottom:
- a kicker in label-sm `on-secondary-muted` ("STARTING SOON · FOOD")
- a Fraunces 24 title with the italic flourish
- a subtitle line
- a gold progress bar on the `secondary-track` background
- a footer: "2 SPOTS LEFT" on the left, a small gold JOIN button on the right

On Feed it shows the next outing. On Outing detail it's "Who's going · 4 of 6" with avatars and "2 friends going".

### Buttons
- **Primary:** gold, navy label, 2px border, hard-md, height 48. One per screen.
- **Secondary:** white, navy label, hard-sm.
- **Danger:** white with red `error` label text. The border stays navy.
- **Icon button:** 44×44, white, hard-sm.

### Chips and filters
- **Time filters** (Today, Tomorrow, This weekend, Past): white chip; selected chip is navy with white text. Past lists outings that are over under an uppercase label for each day.
- **Under the mouse** (laptops) a chip previews its selected color: navy for a time filter, the category's own color for a category filter, with its dot hidden and its label centered while it does. The check icon still appears only once it is selected.
- **Category filters:** white chip with an 8px category-color dot; **selected chip is filled with the category's own color, uses its `on-cat-*` text color, and shows a check icon in place of the dot.** The check means the selection doesn't rely on color alone.
- Chip rows scroll horizontally and bleed past the right margin. Where a row has more chips than fit, a 32px round white button with a chevron sits at the end they continue past, on a strip of the page background that the chips slide under; tapping it moves the row along. It is only there while there is more in that direction. (On the wide website the chips wrap instead, so there are none.)

### Category tag
White pill, 2px border, 8px category dot, label-sm text, no shadow. Used on cards and the detail screen.

### Segmented tabs (Explore / Friends & Groups, Hosted / Joined)
White track with a 2px border, 4px padding and hard-sm. The active segment is a navy pill with white uppercase text; inactive segments are muted text on transparent.

### Inputs
White, 2px border, 12px corners, height 48, hard-sm. The label above sits in label-sm muted. Focus changes the border to `secondary` (navy) and keeps the shadow; don't add a glow.

### List row
White, 2px border, 16px corners, 12px padding, hard-md. Layout: 52px rounded-square avatar (initials in Fraunces), a Fraunces 16 title with a muted subtitle, then a trailing label-sm action (VIEW, REQUESTED). For people, a status dot can sit on the avatar's bottom-right corner.

### Top bar
Sits on the cream background with a 2px bottom border. Root screens show a label-sm kicker ("HI, KAUSHIK"), the display title with its flourish, then on the right a map icon button and the gold header avatar. Detail screens show a back icon button, a centered label-sm title and a share icon button. Text actions in the top bar (CANCEL, LEAVE, REPORT) are label-sm.

### Bottom tab bar
White, 2px top border, soft upward glow. Five items: Feed, Groups, Post, Friends, Profile.
- **Active item:** a 44×44 navy rounded square with a white filled icon, plus a navy label.
- **Inactive items:** muted regular icons with muted labels.
- **Post:** a 52×52 gold square with a navy plus icon and hard-md shadow, sitting slightly higher than the other items.

### Outing detail action bar
Pinned to the bottom: a white bar with a 2px top border. "2 spots left" in Fraunces 18 with a REPORT link under it, then a full-width gold JOIN OUTING button.

### Map
Map preview cards use `map-land`, `map-road` and `map-water`, with a 2px border and hard-md shadow. Pins are gold rounded squares with a navy pin icon and hard-sm shadow. The picked pin, and a pin under the mouse, is a 40×40 navy square with a white icon.

### Date and time pop-ups
The app's own, not the platform's: a cream panel with the 2px navy border, a Fraunces title, stamped buttons, and Cancel and Done at the bottom. In the calendar the chosen day is a navy square, the days between a first and last day are `avatar-fill`, and today has a gold ring. The time pop-up is two large stamped boxes to type the hour and the minutes into, and an AM/PM segmented tab; Done stays greyed out until what is typed is a time.

### Ended outings
A card whose outing is over is covered by a navy scrim at 35% and its time reads "Ended · …", so it doesn't rely on shade alone.

## Iconography

Use **Phosphor** (`phosphor_flutter`): regular weight when inactive, fill weight when active. Default size is 22–24; small inline icons are 16–18. Icon color matches the text next to it: navy on white, white on navy, navy on gold, muted for inactive tabs. Never use emoji as icons.

## Imagery

Profile photos are the only images. They are square-cropped (the student frames the square in a crop pop-up before it is uploaded), sit in a 12px rounded-square frame with a 2px navy border, and get no shadow of their own; the card holding them has the shadow. Without a photo, show initials in Fraunces on `avatar-fill`. No illustrations, gradients or stock art.

## Accessibility

- Text must hit 4.5:1 contrast, including small labels. Every pairing in this file passes. Don't invent new ones without checking.
- Tap targets are at least 44×44.
- Selected states never rely on color alone: active chips get a check icon or a fill change, and the active tab gets a filled icon plus a pill.
- Icon-only buttons need a semantic label (`Semantics(label: ...)` or `tooltip`).

## Flutter implementation notes

- **Single source of truth:** put every hex above in `lib/theme.dart` as `AppColors` constants, named after the keys in this file (`AppColors.primary`, `AppColors.catFood`, `AppColors.onCatFood`). Never hard-code hex values in widgets.
- **Categories:** keep a `Category` enum with `color` and `onColor` getters, so tags and chips can't drift apart.
- **Fonts:** load them with `google_fonts` (`GoogleFonts.fraunces`, `GoogleFonts.inter`) and build a `TextTheme` from the typography keys. For the flourish, use a `Text.rich` with two `TextSpan`s.
- **Hard shadow:** `BoxShadow(color: AppColors.shadow, offset: Offset(4, 4), blurRadius: 0, spreadRadius: 0)`, and offset 2 for hard-sm.
- **Border:** `Border.all(color: AppColors.border, width: 2)`. Draw it with a `BoxDecoration`, not Material elevation. Set Material `elevation: 0` everywhere.
- **Press behaviour:** build one reusable `StampPressable` widget (GestureDetector + AnimatedContainer). On tap-down, translate by 2,2 and remove the shadow; on tap-up, restore. Every button, chip and tappable card uses it.
- **Material components:** if you use them, override `ThemeData` so `ElevatedButton`, `Chip`, `InputDecoration` and `NavigationBar` match the specs above. Otherwise build the custom widgets: `StampCard`, `StampButton`, `StampChip`, `CategoryTag`, `HighlightCard`, `StampTabBar`.
- **Dot texture:** a `CustomPainter` drawing 2px white circles every 16px, clipped to the card's top-right 128×128, at 20% opacity.

## Do's and Don'ts

### Do
- Put a 2px navy border on every card, button, input, chip, tag, avatar and image frame.
- Use hard shadows with no blur (2px or 4px) and collapse them on press.
- Use navy text and icons on gold.
- Fill the selected category filter with its category color and show a check.
- Put an italic Fraunces flourish in at least one heading per screen.
- Keep all labels uppercase with wide letter spacing.
- Keep one loud surface per screen.

### Don't
- Don't put white text on gold.
- Don't use blurred shadows, except the tab bar glow.
- Don't tint borders or shadows any color other than #0A1230.
- Don't use glass, blur or translucent overlays.
- Don't put cream inside cards.
- Don't make content avatars circular.
- Don't use the older Figma values for Errands (#3B7EA1) or Social (#C94F8B) as filled chip backgrounds. They fail contrast; use the values in this file.
- Don't use gradients or pastel washes.
