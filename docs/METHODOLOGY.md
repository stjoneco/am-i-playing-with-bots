# METHODOLOGY.md — Statistical Methodology & Feasibility Verdict

**Core Question:** Can a client-side World of Warcraft 5.4.8 addon produce a scientifically defensible estimate of the percentage of human-controlled vs. automated ("bot") players on a realm?

**Short Answer (Feasibility Verdict):** **No — a calibrated point estimate of "% human" or "% bots" is mathematically non-identifiable from client-side observations alone.** The addon can defensibly report **descriptive observable counts, coverage/completeness diagnostics, and Manski (1990) worst-case partial-identification bounds on the observed sample**, while explicitly preserving `Unknown / Insufficiently Observed` and displaying the non-identifiability notice whenever human-controlled population cannot be reliably isolated.

---

## 1. Formal Estimands & Time-Window Compatibility

All quantities are indexed by a **realm** $r$, **faction scope** $f \in \{\text{Alliance}, \text{Horde}, \text{Both}\}$, and an explicit **time window** $\mathcal{T} = [t_{\text{start}}, t_{\text{end}}]$:

- **$C(r, \mathcal{T}_C)$ — Claimed Count:** Externally reported online count (e.g., manually entered by the user from a website counter; never auto-fetched by the addon). Usually spans $f = \text{Both}$ and an unknown server caching window $\mathcal{T}_C$.
- **$W(r, f, \mathcal{T}_W)$ — Observable `/who` Unique Characters:** Deduplicated characters returned by a `/who` census over $\mathcal{T}_W$. Always paired with completeness metadata:
  - $q_{\text{total}}$: queries scheduled
  - $q_{\text{ok}}$: queries completed under the server cap
  - $q_{\text{capped}}$: queries hitting the cap (49/50) that could not be fully resolved
  - $q_{\text{timeout}}$: queries that timed out or errored
  - **Strict rule:** Never claim a census is complete merely because the queue finished; if $q_{\text{capped}} > 0$ or $q_{\text{timeout}} > 0$, mark the scan **Incomplete / Truncated**.
- **$V(r, f, \mathcal{T}_V)$ — Corroborated In-World Characters:** Unique pseudonymized characters observed directly via local passive signals (`CLEU`, target/mouseover, party/raid/BG, public chat, guild, AH) during $\mathcal{T}_V$. Note: $V$ is a **spatial/temporal convenience sample**, not a random sample of the realm.
- **Observed Sample Partition ($N = H + B + U$):** For any explicitly defined observation set of $N$ unique characters in window $\mathcal{T}$:
  - **$H$ (Human-Corroborated / Human-Like Evidence):** Characters exhibiting strong human-associated observational signals (note: still *not* ground-truth proof of humanity, as Playerbots can mimic many signals).
  - **$B$ (Automation-Like Anomaly Evidence):** Characters exhibiting strong automation-associated anomalies (note: still *not* proof of botting, as legitimate farmers, multiboxers, bank alts, and accessibility users overlap).
  - **$U$ (Unknown / Insufficiently Observed):** Characters observed too briefly or only via coarse signals (e.g., a single `/who` hit or passing mouseover) to classify.

### Strict Time-Window & Entity-Granularity Rules
1. **Never compare mismatched windows:** $W(\mathcal{T}_W)$ and $C(\mathcal{T}_C)$ may only be displayed side-by-side when $|\mathcal{T}_W \cap \mathcal{T}_C|$ overlaps and the exact timestamps and faction scopes are shown together.
2. **Never conflate entities:** Character counts $\neq$ session counts $\neq$ account counts $\neq$ unique human players (alts and multiboxers break 1-to-1 correspondence).

---

## 2. Evaluation of Statistical Methods

### 2.1 Ratio `W / C`
- **Problem:** Confounded by (a) faction split (single-faction `/who` vs. dual-faction website counter), (b) server caching/rolling windows, (c) `WorldSession` vs. in-world `Player` definitions, (d) `/who` truncation at 49/50, and (e) player turnover during multi-minute scans.
- **Verdict:** **Not a bot-percentage estimator.** Only valid as a descriptive comparison when faction scope, scan duration, and truncation count are explicitly shown alongside it.

### 2.2 Capture-Recapture (Lincoln-Petersen, Chapman, Schnabel, Jolly-Seber, Chao)
- **Assumptions required:** Closed population (for LP/Chapman/Schnabel), equal capture probability $p_i = p$ across all individuals, and independent sampling occasions.
- **Why they fail in WoW 5.4.8:**
  1. **Open population:** Logins, logouts, and zone/instance transitions occur continuously during scans.
  2. **Severe catchability heterogeneity ($p_i \neq p$):** World encounters over-sample capital hubs and the user's route while giving instanced/other-zone players $p_i \approx 0$. Under `/who` truncation (49/50), deterministic server ordering repeatedly returns the same subset, inflating recaptures $m_2$ and **downward-biasing** $\hat{N}$.
  3. **Temporal autocorrelation:** Sequential scans are not independent.
- **What remains valid:** **Chao's (1987) nonparametric lower bound** $\hat{N}_{\text{Chao}} = S_{\text{obs}} + \frac{f_1^2}{2 f_2}$ (when $f_2 > 0$) is valid *only* as a conservative **lower bound on observable unique characters** in the sampled niche—never as total realm population and never to separate humans from bots.

### 2.3 Positive-Unlabeled (PU) Learning (Elkan & Noto 2008; Blanchard et al. 2010; Bekker & Davis 2020)
- **Assumptions required:** Error-free positive labels $P$, **SCAR** ($P(s=1 \mid y=1, x) = c$, constant across features $x$), and **irreducibility** (existence of pure-negative anchor regions).
- **Why they fail:**
  1. **SCAR is violated:** Talkative/grouped humans are systematically different from quiet/solo humans.
  2. **No error-free ground truth:** Client-side addons cannot prove any character is human or bot with zero error.
  3. **Irreducibility fails:** Server-side Playerbots overlap the feature support of quiet humans.
- **Verdict:** **Non-identifiable.** Reject PU class-prior estimation.

### 2.4 Latent-Class / Finite Mixture Models (Goodman 1974; Allman et al. 2009)
- **Assumptions required:** Conditional (local) independence of $\ge 3$ observed indicators given the latent class (Human vs. Bot).
- **Why they fail:** Observable WoW heuristics (*no guild*, *no public chat*, *low-level in city*, *repetitive zone*) are strongly correlated **within legitimate human subgroups** (bank alts, fresh alts, soloers, RPers). Violating local independence absorbs legitimate quiet humans into the "Bot" latent class.
- **Verdict:** **Invalid / misleading.** Reject latent-class mixture point estimates.

### 2.5 Bootstrap & Confidence Intervals (Künsch 1989; Politis & Romano 1994; Meng 2018)
- **Problem 1 (Temporal autocorrelation):** Naive i.i.d. bootstrap underestimates variance on correlated time-series observations.
- **Problem 2 (Big Data Paradox — Meng 2018):** Resampling measures sampling variance, **never selection bias**. On a non-probability convenience sample (e.g., standing in Shrine of Seven Stars), collecting more observations shrinks a bootstrap CI around a **biased value**, driving true coverage toward 0%.
- **Verdict:** **Do not display confidence/credible intervals** for realm-wide human or bot percentages.

### 2.6 Manski Partial Identification / Worst-Case Bounds (Manski 1990)
- **Rule:** Never drop $U$ (Unknown / Insufficiently Observed) from the denominator.
  - Complete-case ratio $\frac{H}{H+B}$ implicitly assumes MCAR, which is false (e.g., $H=20, B=10, U=70$ is **NOT** 67% human—it is 20% human-corroborated, 10% automation-anomaly, 70% unknown).
- **Sharp No-Assumption Bounds (for the observed sample $N = H + B + U$):**
  $$\text{Observed Human-Evidence Share} \in \left[\frac{H}{N},\; \frac{H + U}{N}\right], \qquad \text{Observed Anomaly Share} \in \left[\frac{B}{N},\; \frac{B + U}{N}\right]$$
- **Interpretation:** The bound width $\frac{U}{N}$ honestly communicates **epistemic ignorance**. Even these bounds apply *only* to the observed sample $N$ and assume $H$ and $B$ themselves are not misclassified—which cannot be guaranteed client-side.

### 2.7 Sensitivity Analysis
To prevent false precision, any optional experimental view (Milestone 4) must show how observed-sample bounds move under explicit sensitivity parameters (e.g., if 10%–50% of $B$ are false-positive humans or 10%–50% of $H$ are sophisticated Playerbots), demonstrating directly to the user how fragile any point estimate would be.

---

## 3. Final Methodological Decision for Milestone 4

1. **No calibrated human-% point estimator will be implemented**, because none is statistically defensible from client-side 5.4.8 observations.
2. **No confidence/credible intervals** will be displayed for realm-wide population composition.
3. The UI will display:
   - **Descriptive observable evidence** (`W`, `V`, passive activity summaries, census completeness/truncation diagnostics, multi-day trends when data density justifies them).
   - **Explicit `Unknown / Insufficiently Observed` share** (`U / N`) and **Manski observed-sample bounds** (with sensitivity disclosure).
   - The mandatory plain-English notice whenever human-controlled population cannot be reliably identified (which is the default state for client-only observation):
     > *"Insufficient evidence to estimate the human-controlled population reliably."*

---

## 6. Transparent 5-Tier Behavioral Evidence Scorer & On-Demand Projection (`ADR-005`, `v0.1.0-alpha.2`)

To make local signal composition inspectable without inventing calibrated probabilities or per-player accusations, `Analysis/EvidenceScorer.lua` classifies ephemeral, pseudonymized in-memory session entities into 5 **behavioral evidence tiers** in strict priority order:

| Tier | Label | Deterministic Observable Rule (`EvidenceScorer.THRESHOLDS`) |
|---|---|---|
| 5 | **Bot-Like** (`bot_like`) | (`distinctHours >= 18` AND `passiveSources == 0` AND `whoScans >= 10`) OR (`anomalyFlags >= 2` AND `passiveSources == 0`) |
| 4 | **Likely Bot-Like** (`likely_bot_like`) | (`whoScans >= 5` AND `distinctHours >= 3` AND `passiveSources == 0`) OR (`anomalyFlags >= 1` AND `passiveSources <= 1`) |
| 1 | **Human-Like** (`human_like`) | `anomalyFlags == 0` AND ((`passiveSources >= 2` AND `distinctHours >= 2`) OR `passiveSources >= 3`) |
| 2 | **Likely Human** (`likely_human`) | `anomalyFlags == 0` AND `passiveSources >= 1` |
| 3 | **Unknown / Insufficient** (`unknown`) | Default fallback (including `/who`-only entities with `< 5` scans or `< 3` distinct hours) |

*Note on `anomalyFlags`:* Public chat checks for `>= 3` exact consecutive identical normalized messages by the same pseudonymized author using an ephemeral salted message hash (zero raw chat text is ever stored).

### On-Demand Projection vs. Announced Online (`C`)
- By default, the Dashboard displays **only direct local observed counts and signal shares** (zero auto-extrapolation).
- When the user enters a static `Announced Online (C)` figure and clicks **Compare** (default scope: **Unified Realm / Cross-Faction**):
  - All 5 tier shares are computed over `N = H_like + L_human + Unknown + L_bot + B_like` (**never dropping `Unknown`**).
  - Projected split out of `C`: `projected[tier] = round(C * count[tier] / N)`.
  - `projectedRealPlayers = projected.human_like + projected.likely_human` (explicitly excluding `Unknown`).
  - `unobservedGap = max(0, C - N)`.
  - Always paired with the honest **Manski `[Min, Max]` range**: `[round(C * (H_like + L_human)/N), round(C * (H_like + L_human + Unknown)/N)]` and the disclaimer *"Experimental client-side signal projection—not server ground truth."*

### Capped Evidence Strength Meter
A deterministic `0–100` coverage score combines temporal hours observed (up to 35 pts), active passive sources (up to 25 pts), clean `/who` coverage (up to 25 pts), and multi-day sample depth (up to 15 pts), mapped to `Very Low` (`<25`), `Low` (`<50`), `Low-Moderate` (`<75`), and **`Moderate (Client-Side Limit)`** (`>=75`). It is **hard-capped at `Moderate`** because server-side bots and server counters remain outside the client's trust boundary.
