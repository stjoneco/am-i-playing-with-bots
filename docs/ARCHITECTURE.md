# ARCHITECTURE.md — Modular Addon & Pipeline Architecture

## 1. Design Principles
- **Strict Separation of Concerns:** The analytical, storage, and scheduling core (`Core/`, `Storage/`, `Census/`, `Collectors/`, `Analysis/`) is **pure Lua 5.1** with zero direct WoW API calls. All WoW 5.4.8 calls live in `Compatibility/Adapter548.lua`, `UI/Dashboard.lua`, and the thin bootstrap at the bottom of `Core/Init.lua`.
- **Standalone Testability:** Because the core has no WoW globals dependency, every module runs directly under `lupa.lua51` (`_VERSION == "Lua 5.1"`) with a faithful 5.4.8 mock.
- **Passive by Default & Bounded Overhead:** No per-frame allocations in event handlers; bounded ring-buffer logs (`MAX_LOG_ENTRIES = 200`); bounded session sets (`MAX_SESSION_ENTITIES = 10000`).

---

## 2. Module Map (`AmIPlayingWithBots/`)

| Module | Responsibility | WoW API Coupling |
|---|---|---|
| `AmIPlayingWithBots.toc` | Interface `50400`, metadata, `SavedVariables: AmIPlayingWithBotsDB`, deterministic load order. | WoW loader |
| `Localization/enUS.lua` | Plain-English strings, mandatory non-ground-truth and non-identifiability notices. | None |
| `Core/Constants.lua` | Schema version, Gate B defaults, observation categories, source identifiers. | None |
| `Core/Utils.lua` | Pure Lua 5.1 helpers: `Trim`, `DeepCopy`, salted `Pseudonymize`, `HourBucket`, `Clamp`, `FormatPercent`. | None |
| `Core/Logger.lua` | Bounded in-memory diagnostic ring buffer + optional chat printer. | Injected printer |
| `Compatibility/Adapter548.lua` | Build/capability detection (`GetBuildInfo`), realm/faction/zone queries, `OnUpdate` timer scheduler (NO `C_Timer`). | WoW 5.4.8 (`50400`) |
| `Storage/Database.lua` | Schema v1 defaults, validation, Gate B sanitization, corruption recovery, retention pruning, confirmed wipe + salt rotation. | None |
| `Core/Pipeline.lua` | 8-stage pipeline: `Observation → Validation → Normalization → Deduplication → Storage → Aggregation → Analysis → Presentation`. | None |
| `Census/WhoCensus.lua` | Policy-gated `/who` census scheduler (disabled by default, opt-in, conservative rate limit, recursive subdivision, honest completeness). | Adapter-injected |
| `Collectors/PassiveBase.lua` | Passive collector registry and lifecycle dispatcher. | Adapter-injected |
| `Collectors/PassiveCollectors.lua` | 6 low-overhead passive collectors (`CLEU`, target/mouseover, aggregate public chat, guild roster, group/BG, on-browse AH) with canonicalized `name-realm` deduplication. | Adapter-injected |
| `Analysis/Summary.lua` | Descriptive session summary & Manski (1990) observed-sample bounds (never drops `Unknown`). | None |
| `Analysis/History.lua` | Time-windowed historical rollups, density-gated trends (`>= 6` hours), qualitative data quality, and privacy-safe aggregate JSON export. | None |
| `Analysis/Sensitivity.lua` | Misclassification sensitivity bounds, Chao (1987) observable lower bound, and time-window-validated `W` vs `C` contextual comparison. | None |
| `UI/Dashboard.lua` | Native 5.4.8 movable frame (`SetBackdrop`, `UIPanelCloseButton`, `UIPanelButtonTemplate`), live status & disclaimers. | WoW 5.4.8 FrameXML |
| `Core/Init.lua` | Wires `ADDON_LOADED`, `PLAYER_LOGIN`, `PLAYER_LOGOUT`, and `/aipwb` slash commands. | Thin WoW bootstrap |

---

## 3. Data Flow Pipeline

```
Passive Event / Opt-In Census
   │
   ▼
1. Observation      (raw source, rawId, timestamp, optional zone/category)
2. Validation       (reject malformed/invalid source/missing ID/negative timestamp)
3. Normalization    (immediately hash rawId -> "p_<8hex>" using local salt; default category = "unknown")
4. Deduplication    (bounded in-RAM session & hour sets; never drop "unknown")
5. Storage          (update aggregate-only AmIPlayingWithBotsDB hourly bucket)
6. Aggregation      (roll up per-source and per-category counts)
7. Analysis         (compute descriptive counts + Manski bounds + non-identifiability notice)
8. Presentation     (refresh Dashboard if shown, or print via /aipwb status)
```
