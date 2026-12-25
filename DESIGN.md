# Design System Tokens — Room Rental App (Soft Pastel Glassmorphic)

---
name: Soft Pastel Glass
colors:
  brand-blue: '#347AE2' # logo only
  primary: '#1D5FC4'
  background-start: '#E2EDFC'
  background-end: '#EDF4FE'
  surface-glass: '#FFFFFF'
  surface-glass-opacity: '1.0'
  surface-card: '#FFFFFF'
  text-primary: '#14181F'
  text-secondary: '#414B5A'
  text-muted: '#5B6676'
  primary-pill: '#1D5FC4'
  on-primary-pill: '#FFFFFF'
  accent-green: '#22C55E'
  verified-bg: '#DCFCE7'
  verified-text: '#15803D'
  accent-red: '#EF4444'
  alert-bg: '#FEE2E2'
  alert-text: '#B91C1C'
  neutral-pill: '#F1F5F9'
  neutral-pill-text: '#334155'
  border-soft: '#D9E1EC'
  input-border: '#8A97A8'
  divider: '#CBD5E1'

typography:
  font-family: Anek Malayalam
  display-lg:
    fontSize: 34px
    fontWeight: '800'
    lineHeight: '1.2'
  headline-md:
    fontSize: 24px
    fontWeight: '700'
    lineHeight: '1.3'
  title-sm:
    fontSize: 18px
    fontWeight: '700'
    lineHeight: '1.4'
  body-md:
    fontSize: 16px
    fontWeight: '500'
    lineHeight: '1.5'
  label-sm:
    fontSize: 14px
    fontWeight: '600'
    lineHeight: '1.2'

rounded:
  sm: 8px
  md: 16px
  lg: 24px
  xl: 28px
  full: 9999px

shadows:
  soft-glass:
    color: '#000000'
    opacity: 0.06
    blurRadius: 20px
    spreadRadius: 0px
    offsetY: 8px

---

## 1. Overview & Aesthetics

The design system shifts the Room Rental Application from a cold administrative ledger aesthetic into a warm, soft, glassmorphic experience. It features:
- **Soft Pastel Canvas**: A gentle diagonal gradient from sky blue (`#E2EDFC`) to ice blue (`#EDF4FE`).
- **Frosted Glass Cards**: Solid white surfaces with soft 24–28px rounded corners and wide, subtle drop shadows.
- **Solid Blue Active Pills**: High-contrast `#1D5FC4` pill buttons and active tab/filter chips with crisp white text.
- **Typography**: Anek Malayalam at width 95 for all text, with Anek Devanagari and Anek Tamil for Hindi and Tamil letters, and tabular figures for financial metrics. The font files are in the app, so text looks right without internet. Bold is weight 700 and normal text 500, because thinner letters are hard to read for elderly users. `tools/fonts/make_anek_fonts.py` makes the files.

### Design for elderly users (applies to every screen)

Most people who use this app are elderly. Every new or changed screen must follow these rules:
- **Text**: body text is 16px or larger, supporting text about 14px, and nothing on screen goes below 12px. Check every screen on a 360px wide phone at the "Extra large" text size (1.3).
- **Contrast**: text is at least 4.5:1 against its background. Use `primary` for blue text and buttons, never the lighter logo blue.
- **Touch**: buttons and icons are at least 44px, main buttons 56px. Keep one clear main action per screen.
- **Words**: use short everyday words in sentence case ("Guests have to pay you", "Add new guest"), not terms like ledger, tariff, allocate or occupancy.
- **Home screen**: money first, then the main actions, then beds and counts. Each block says one thing.

## 2. Police & Aadhaar Verification Adaptation Guidelines

Because this app handles official guest records, identity verification details, and police reporting, identity elements require strict trust patterns:
- **Structured ID Cards**: Guest identity and Aadhaar photo modules maintain clear visual hierarchy with subtle borders and clear section headers.
- **Icon + Label Badges**: Status badges must **never rely on color alone**. Every status pairs an explicit icon with clear text (e.g. green checkmark + `"VERIFIED"`, red alert icon + `"BLACKLISTED"`).
- **Audit-Ready Export**: PDF and Report screens provide explicit, highly visible download and date-filtering controls.

## 3. UI Component Tokens

### Buttons & Selection
- **Active / Primary Button**: Solid blue pill (`#1D5FC4`) with white text, full radius (`9999px`).
- **Secondary / Action Chip**: Soft gray pill (`#F1F5F9`) with dark slate text (`#334155`).
- **Filter Chips**: Inactive chips use neutral light-gray background; selected chip transforms into solid blue pill with white text.

### Stat Cards & Indicators
- **Occupancy Ring**: Dual-tone ring with soft pastel green track and active green fill.
- **Numeric Tables**: Use tabular figures (`fontFeatures: [FontFeature.tabularFigures()]`) for monetary balances and payment histories.

### Avatars & Media
- **Guest Photos**: Circular avatars with a thin green ring for verified guests or red ring for blacklisted guests.
- **Photo Viewer**: Edge-to-edge full-screen viewer with dark scrim overlay and translucent rounded close button.

## Two styles

The phone app has two looks, chosen on a new phone after the language and later in
Settings > App style (`lib/core/constants/app_style.dart`):

- **Elderly**: everything above. It is also the look until somebody chooses.
- **Youth**: same colours, text at 0.9 of the elderly size, buttons 42 to 44 px high
  with 12 px corners, cards with 14 to 16 px corners, a slim white title bar, a flat
  menu and its own home screen (`youth_home.dart`).

Write sizes for a new screen as `styled(elderly, youth)`, and button outlines as
`buttonShape()`. Text gets smaller by itself. The desktop web app has no styles.
