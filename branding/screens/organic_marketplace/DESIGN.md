---
name: Organic Marketplace
colors:
  surface: '#f9f9ff'
  surface-dim: '#cfdaf2'
  surface-bright: '#f9f9ff'
  surface-container-lowest: '#ffffff'
  surface-container-low: '#f0f3ff'
  surface-container: '#e7eeff'
  surface-container-high: '#dee8ff'
  surface-container-highest: '#d8e3fb'
  on-surface: '#111c2d'
  on-surface-variant: '#404944'
  inverse-surface: '#263143'
  inverse-on-surface: '#ecf1ff'
  outline: '#707974'
  outline-variant: '#bfc9c3'
  surface-tint: '#2b6954'
  primary: '#003527'
  on-primary: '#ffffff'
  primary-container: '#064e3b'
  on-primary-container: '#80bea6'
  inverse-primary: '#95d3ba'
  secondary: '#006a63'
  on-secondary: '#ffffff'
  secondary-container: '#99efe5'
  on-secondary-container: '#006f67'
  tertiary: '#442800'
  on-tertiary: '#ffffff'
  tertiary-container: '#623c00'
  on-tertiary-container: '#f69f0d'
  error: '#ba1a1a'
  on-error: '#ffffff'
  error-container: '#ffdad6'
  on-error-container: '#93000a'
  primary-fixed: '#b0f0d6'
  primary-fixed-dim: '#95d3ba'
  on-primary-fixed: '#002117'
  on-primary-fixed-variant: '#0b513d'
  secondary-fixed: '#9cf2e8'
  secondary-fixed-dim: '#80d5cb'
  on-secondary-fixed: '#00201d'
  on-secondary-fixed-variant: '#00504a'
  tertiary-fixed: '#ffddb8'
  tertiary-fixed-dim: '#ffb95f'
  on-tertiary-fixed: '#2a1700'
  on-tertiary-fixed-variant: '#653e00'
  background: '#f9f9ff'
  on-background: '#111c2d'
  surface-variant: '#d8e3fb'
typography:
  headline-lg:
    fontFamily: Inter
    fontSize: 24px
    fontWeight: '700'
    lineHeight: 32px
  headline-md:
    fontFamily: Inter
    fontSize: 20px
    fontWeight: '600'
    lineHeight: 28px
  headline-sm:
    fontFamily: Inter
    fontSize: 18px
    fontWeight: '600'
    lineHeight: 24px
  price-lg:
    fontFamily: Inter
    fontSize: 18px
    fontWeight: '700'
    lineHeight: 24px
  price-md:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '700'
    lineHeight: 22px
  product-title:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '600'
    lineHeight: 20px
  body-default:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
  body-muted:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
  label-sm:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '600'
    lineHeight: 16px
  badge:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '700'
    lineHeight: 16px
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  gutter: 1rem
  gutter-sm: 0.75rem
  margin: 1rem
  margin-lg: 1.5rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 0.75rem
  space-lg: 1rem
  space-xl: 1.5rem
---

## Brand & Style

The design system establishes a high-trust, functional mobile marketplace aesthetic for everyday essentials. It blends organic, high-end commerce principles with systematic, utility-first clarity. The experience is tailored for intentional shoppers seeking friction-free grocery and pantry procurement. 

The emotional signature is grounded, pristine, and calm:
- **Quiet Utility:** Content and inventory are heroed without artificial friction, non-standard ornamentation, or aggressive sales theatrics (avoid decorative icons, visual clutter, and repetitive trust badges).
- **Tactile Organic Modernism:** Surfaces feel crisp and physical through structured whites, soft 8px radii, and rich evergreen focal points.
- **Pristine Hygiene:** Generous breathing room, clear demarcation lines, and absence of tinted banding foster clean visual clarity.

## Colors

The palette leverages a natural hierarchy centered on evergreen depth, precise teal accents, and purposeful utility tokens.

### Palette Architecture
- **Primary (`#064E3B` - Evergreen):** The dominant authority tone. Applied to header typography, primary CTA buttons, active state indicators, and key navigational milestones.
- **Secondary (`#0F766E` - Deep Teal):** Secondary accentuation used for sub-actions, contextual highlights, active selection indicators, and filtered states.
- **Tertiary / Accent (`#F59E0B` - Turmeric Gold):** Strictly reserved for monetary incentive surfaces such as discount badges and promotional tags. Always pair with dark slate foreground text (`#1E293B`) to preserve legibility.
- **Success (`#10B981` - Fresh Sprout):** Functional affirmative signal for in-stock statuses, cart additions, and verified milestone checkmarks.
- **Background (`#F8FAFC` - Clean Pearl):** Neutral, high-luminance canvas creating contrast against pure white cards. No colored background bands or alternating section washes are permitted.
- **Surface (`#FFFFFF` - Pure White):** The singular card and sheet background tone.
- **Borders & Dividers (`rgba(0, 0, 0, 0.06)` or `#E2E8F0`):** Micro-contrast line work separating spatial layers without visual heaviness.
- **Neutral Core (`#1E293B` - Deep Slate):** Primary body and title colorway. Secondary metadata maps to `#64748B`.

## Typography

The typography scale utilizes **Inter** exclusively to ensure an uncompromised, contemporary grotesque rhythm tailored for dense handheld shopping interfaces.

### Core Rules
- **Hard Floor Constraint:** Never set any text smaller than `12px`. All captions, legal disclosures, weight descriptors, and badge elements bottom out strictly at `12px` (`body-muted`, `label-sm`, `badge`).
- **Product Nomenclature:** Product titles use `14px` (`product-title`) with a `600` weight, guaranteeing balance between readability and multi-line density.
- **Monetary Hierarchy:** Commercial prices must command immediate recognition. Use `16px` to `18px` in weight `700` (`price-md`, `price-lg`). Strikethrough comparison prices use `12px` or `14px` regular in `#94A3B8`.
- **Elimination of Decorative Flourishes:** No cursive, decorative serif, or low-contrast display forms. Keep tracking standard (`0` to `-0.01em` on headlines).

## Layout & Spacing

The layout is optimized for single-hand mobile utility, organized on an 8-point base grid (with a 4-point micro-step for tight packaging indicators).

### Structure
- **Screen Margins:** Standard mobile canvas padding is `1rem` (16px), expanding to `1.5rem` on larger mobile viewports.
- **Rhythm & Sectioning:** Each functional grouping (e.g., categories, active baskets, delivery slots, product carousels) is contained within a distinct single card per section. Do not string together continuous edge-to-edge lists without card boundaries.
- **Breathing Space:** Section containers are spaced `1.5rem` apart vertically to avoid visual fatigue. Avoid full-bleed colored background bands across the viewport; the light pearl canvas (`#F8FAFC`) remains consistently visible behind white modules.

## Elevation & Depth

Visual hierarchy is maintained primarily through micro-borders and soft, tinted ambient diffusion, preserving an open and clean atmosphere.

### Depth Tiers
- **Tier 0 (Canvas):** `#F8FAFC` base application plane. Completely flat.
- **Tier 1 (Cards & Product Modules):** `#FFFFFF` fill with a crisp boundary outline (`1px solid rgba(0, 0, 0, 0.06)` or `#E2E8F0`). Under natural state, elevation is flat or accompanied by a barely perceptible drop: `box-shadow: 0 1px 3px rgba(15, 118, 110, 0.04)`.
- **Tier 2 (Floating Action Bars / Sticky Cart Trays):** Elevated off the lower viewport with `box-shadow: 0 -4px 16px rgba(6, 78, 59, 0.06)` combined with a top border in `rgba(0, 0, 0, 0.05)`.
- **Tier 3 (Modals & Bottom Sheets):** Deep, diffused grounding: `box-shadow: 0 20px 25px -5px rgba(15, 23, 42, 0.15), 0 8px 10px -6px rgba(15, 23, 42, 0.1)`.

## Shapes

The design uses balanced, soft geometry (`roundedness: 2`) that feels organic yet structurally ordered:
- **Base Components (Inputs, Buttons, Cards):** `0.5rem` (8px) radius. This imparts a tailored, approachable touch without appearing overly playful.
- **Badges & Inline Chips:** `0.5rem` (8px) or fully rounded pill (`9999px`) where appropriate for quick visual scanning.
- **Modal Sheets:** Top corners adopt `1rem` (16px) or `1.5rem` (24px) to signal gesture-driven dismissal.

## Components

### Buttons
- **Primary:** Background `#064E3B`, label `#FFFFFF` (14px, weight 600), height 48px, radius 8px (`0.5rem`). Tap states darken to `#04382A`.
- **Secondary:** Background transparent, border `1.5px solid #0F766E`, label `#0F766E` (14px, weight 600), height 48px.
- **Quantity Selector Buttons:** Compact steppers within cards use a soft neutral fill (`#F1F5F9`) with primary evergreen iconography, height 36px.

### Cards
- **Product & Category Cards:** Grounded with `#FFFFFF` background, standard 8px radius, and outline `1px solid rgba(0, 0, 0, 0.06)`. Padding is 12px or 16px. Never use heavy dropped black shadows or decorative full-card colored tints.

### Chips & Filter Pills
- **Inactive:** `#FFFFFF` background, `1px solid #CBD5E1` border, `#1E293B` text (12px, weight 600), height 32px.
- **Active:** `#064E3B` background, border `#064E3B`, `#FFFFFF` text.

### Discount & Status Badges
- **Discount Badge:** Solid Turmeric Gold `#F59E0B` fill, `#1E293B` text (12px, weight 700), 4px to 6px border radius, padding 2px 8px.
- **In-Stock / Step Ticks:** Fresh Sprout `#10B981` used for check indicators and micro-status tags, paired with an ultra-light tint background (`rgba(16, 185, 129, 0.1)`) and `#065F46` label.

### Input Fields
- Height 48px, background `#FFFFFF`, border `1px solid #CBD5E1`, radius 8px (`0.5rem`). Placeholder text set to `#94A3B8` (14px). Focused state transitions border to `#0F766E` with a 1px ring.

### Lists & Line Items
- Clean tabular rows partitioned by hairline borders (`#F1F5F9`). Avoid full card nesting within lists. Product titles sit at `14px`, metadata (e.g., "500g", "Pack of 2") at `12px` (`#64748B`), and prices at `16px bold`.