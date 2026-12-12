# How AI was used

Working log, filled in as we go. Times are UTC.

## Phase 1: plan

| Time | Step | Who / model | Result |
|---|---|---|---|
| 17:46 | Brief from Alireza, phases and checkpoints | Alireza | |
| 17:47 | Fork, clone, read spec and data | Lead (Opus) | 200 vehicles; 60 have no reserve, 161 no buy now, 112 no bids yet |
| 17:47 | Competitor research (OPENLANE, ACV, Copart, Manheim, eBay) | Research agent (Sonnet) | docs/RESEARCH.md. Could not open native apps, UI claims marked inferred |
| 17:48 | Mockups in a Claude design canvas | Lead (Opus) | First 8 artboards, light and dark |
| 17:51 | Alireza adds: balance older traditional dealers and young tech-forward ones | Alireza | Persona note on the canvas and in PLAN.md |
| 17:53 | UI/UX and accessibility review, cold | Reviewer (Fable) | Failed 6 must-fix items, see PLAN.md Mockups section |
| 17:58 | Fix pass on the mockups | Lead (Opus) | Most must-fix items fixed, 11 artboards. Open items listed in PLAN.md |
| 18:00 | Advisor check of the lead's work | Advisor | Caught: competitor UI never actually looked at, iPad/Mac board missed the fixes, docs overclaimed, layout overflow |
| 18:00 | Gap check of the brief against the spec, asked for by Alireza | Coordinator's advisor | SVG image risk (confirmed with curl), nullables, submission details. Added to PLAN.md |
| 18:01 | Looked at real OPENLANE Canada and Copart App Store screenshots | Lead (Opus), in-app browser | Added status segmented control and watch heart |
