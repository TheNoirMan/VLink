---
name: "VLink Outdoor Light Design System"
description: "High-contrast, sunlight-readable light theme for VLink roadside assistance and vehicle service in Chennai."
---

## Overview

VLink is a calm, practical roadside assistance and vehicle service app for bike and car riders in Chennai and Sriperumbudur. The visual language prioritizes **outdoor sunlight legibility**, immediate clarity under roadside stress, and zero visual clutter. Surfaces stay crisp and airy with generous spacing, thin neutral borders, very light shadows, and a single sans-serif typeface.

## Colors

The palette anchors on **Aqua Splash** (`#85CED1`) for primary actions and active states, always paired with **Deep Teal Ink** (`#0F2A2E`) for text and icons—never white on aqua. Surfaces use cool off-white (`#F6FAFA`) with pure white cards (`#FFFFFF`) and thin borders for clear separation in bright daylight. Semantic colors (`success`, `warning`, `danger`) are reserved strictly for status, pricing clarity, and pin differentiation.

```yaml
colors:
  aqua-splash: "#85CED1"
  deep-teal-ink: "#0F2A2E"
  primary: "#85CED1"
  on-primary: "#0F2A2E"
  primary-container: "#D9F6FB"
  on-primary-container: "#0F2A2E"
  surface: "#F6FAFA"
  on-surface: "#0F2A2E"
  on-surface-muted: "#314B4F"
  card: "#FFFFFF"
  on-card: "#0F2A2E"
  surface-subtle: "#E8F3F3"
  on-surface-subtle: "#1A3438"
  outline: "#BEC8C8"
  outline-variant: "#DAE4E4"
  success: "#1E7F4F"
  on-success: "#FFFFFF"
  success-container: "#E6F4EC"
  on-success-container: "#002110"
  warning: "#B7791F"
  on-warning: "#0C2226"
  warning-container: "#FFEEDE"
  on-warning-container: "#472A00"
  danger: "#C0392B"
  on-danger: "#FFFFFF"
  danger-container: "#FFEDEA"
  on-danger-container: "#690001"
```

## Typography

A single sans-serif family—**Instrument Sans**—provides clean geometric clarity and generous counters for effortless reading outdoors in sunlight. Headings are large and confident, while body copy sits at `16px` (`body-md` and `body-lg`) for comfortable mobile legibility.

```yaml
typography:
  headline-lg:
    fontFamily: "Instrument Sans"
    fontSize: 28px
    fontWeight: 700
    lineHeight: 34px
    letterSpacing: -0.4px
  headline-md:
    fontFamily: "Instrument Sans"
    fontSize: 22px
    fontWeight: 700
    lineHeight: 28px
    letterSpacing: -0.2px
  title-lg:
    fontFamily: "Instrument Sans"
    fontSize: 20px
    fontWeight: 600
    lineHeight: 26px
    letterSpacing: -0.1px
  title-md:
    fontFamily: "Instrument Sans"
    fontSize: 18px
    fontWeight: 600
    lineHeight: 24px
    letterSpacing: 0px
  body-lg:
    fontFamily: "Instrument Sans"
    fontSize: 16px
    fontWeight: 500
    lineHeight: 24px
    letterSpacing: 0px
  body-md:
    fontFamily: "Instrument Sans"
    fontSize: 16px
    fontWeight: 400
    lineHeight: 24px
    letterSpacing: 0px
  label-lg:
    fontFamily: "Instrument Sans"
    fontSize: 16px
    fontWeight: 600
    lineHeight: 20px
    letterSpacing: 0px
  label-md:
    fontFamily: "Instrument Sans"
    fontSize: 14px
    fontWeight: 600
    lineHeight: 18px
    letterSpacing: 0px
  label-sm:
    fontFamily: "Instrument Sans"
    fontSize: 12px
    fontWeight: 600
    lineHeight: 16px
    letterSpacing: 0.2px
```

## Layout & Spacing

Mobile-first fluid layout (`390px` viewport) built on an `8px` spacing grid with `4px` micro-steps. Interactive buttons are at least `48px` tall (`min-h-[48px]`) for reliable one-handed tapping on the roadside.

```yaml
spacing:
  xs: 4px
  sm: 8px
  md: 12px
  lg: 16px
  xl: 24px
  2xl: 32px
  page-margin: 16px
```

## Elevation & Depth

Surfaces rely on crisp `1px` borders (`border-outline-variant` or `border-outline`) and very light shadows (`shadow-sm`) rather than heavy drop shadows or blur. No gradients, glassmorphism, or backdrop blurs are used.

## Shapes

Every card, button, input, and chip uses a `12px` corner radius (`rounded-md` / `rounded`) for a calm, approachable, and structured feel. Pill shapes (`rounded-full`) are reserved for map filter chips and status badges.

```yaml
rounded:
  sm: 8px
  DEFAULT: 12px
  md: 12px
  lg: 16px
  full: 9999px
```

## Motion & Micro-interaction

No videos, gradients, or decorative animation. Only fast, functional state feedback on tap and focus.

```yaml
motion:
  state-change:
    duration: 100ms
    delay: 0ms
    timingFunction: ease-out
```

## Voice & Content Strategy

- **Tone:** Calm, direct, and reassuring. Speak plainly in Indian English with realistic Chennai and Sriperumbudur landmarks (NH-48, SIPCOT, Rajiv Gandhi Memorial).
- **Currency & Units:** Always use `₹` for Indian Rupees and `km` / `min` for distance and ETA.
- **Do's and Don'ts:**
  - **DO** use `#0F2A2E` (`text-on-primary`) on `#85CED1` (`bg-primary`).
  - **DO NOT** place white text or white icons on `#85CED1` (`bg-primary`).
  - **DO NOT** use videos, gradients, or decorative animations.
  - **DO** keep all primary buttons at least `48px` tall.

## Components

Component implementations live as individual HTML sticker sheet files in
`components/`. Each file contains the canonical, styled HTML components with
`<!-- COMPONENT: name -->` comment markers. Read each file before use.

- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Card** → `@components/card.html` — `card-elevated`, `card-action`, `card-interactive`, `card-interactive-2`
- **Chip** → `@components/chip.html` — `chip-action`, `chip-input`, `chip-with-icon`
- **Input Field** → `@components/input-field.html` — `input-field-text`, `input-field-icon`
- **Typography** → `@components/typography.html` — `typography-display`, `typography-body`, `typography-label`
