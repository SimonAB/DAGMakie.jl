# Roadmap

DAGMakie.jl is the graphical and interactive foundation of the CDCS
[Causal Workbench RFC](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/CAUSAL_WORKBENCH_RFC.md).
The architecture separates a pure-Julia [`DAGState`](@ref) and validated
command bus from replaceable views: a 60fps browser SVG studio for direct
manipulation, `DAGMakie` + `CairoMakie` for publication figures, and pluggable
Makie panes for dynamical and statistical outputs.

## Phase 0 & Phase 1 — Interactive DAG Studio (implemented in DAGMakie.jl)

Core static plotting remains lean (`Graphs`, `Makie`, `GraphMakie`); studio
and identification features activate through optional package extensions.

- **Pure-Julia reactive core:** immutable [`NodeID`](@ref)s, separated
  semantic/layout/query state, validated commands with atomic cycle rejection
  in DAG mode, undo/redo, and `dagplot(state::DAGState)` preserving exact
  canvas coordinates.
- **Browser studio (`dag_studio`):** Bonito + thin SVG frontend with 60fps
  node dragging, directed/bidirected edge creation, wide edge click hitboxes,
  `Delete`/`Backspace` removal, inline visual legend, and per-tab session
  isolation.
- **Pearlian identification & diagnostics:** inclusion-minimal adjustment sets
  for **total effects** (backdoor, covariate adjustment, frontdoor),
  **controlled direct effects** (``P(Y \mid \operatorname{do}(X, M))``), and
  **natural indirect effects** (Pearl's mediation formula); live
  `Preview do(·)` graph surgery (``G_{\overline{W}}``); ghost-edge hover
  previews; offline MathML formulas with **Copy LaTeX**; and regression
  coverage of all 18 good/bad control models in Cinelli, Forney & Pearl (2024).
- **Reproducibility & export:** bidirectional **Julia** (default) and
  **DAGitty** code drawer, plus one-click `CairoMakie` SVG and PDF export.

## Phase 2 — Time-Scrubber & Executable Dynamics (implemented in `CausalWorkbench.jl`)

Higher-level dynamical and estimation layers live in the companion
[CausalWorkbench.jl](https://simonab.github.io/CausalWorkbench.jl/dev/) package,
which mounts `DAGMakie`'s canvas and command bus via multiple dispatch on
`dag_studio(...)` while keeping `DAGMakie.jl` free of SciML and estimation
dependencies.

- **Interactive temporal unrolling (`unroll_state`, `temporal_panel`):** exposes
  `CausalDynamics.jl` orthogonal temporal fields (`temporal_support`,
  `value_representation`, `ReferentSpec`, edge lags) with a horizon scrubber
  animating rolled feedback graphs into time-indexed slices and exporting
  runnable `CausalDynamics` + `dagplot_temporal` Julia code.
- **Executable mechanisms & on-node sparklines (`NodeMechanism`,
  `ExecutableIntervention`, `simulate_workbench`, `simulation_panel`):**
  deterministic topological simulation supporting observational baselines, hard
  `do(X_t = v)` interventions, and LMTP additive shifts, rendered as
  Tufte-style per-variable sparklines with strict non-descendant invariance
  badges and unit-level shared-`U` counterfactuals.

## Phase 3 — Data Falsification & Semiparametric Estimation (implemented in `CausalWorkbench.jl`)

- **Testable-implication falsification (`bind_data_columns`,
  `implied_independences`, `test_implications`, `data_panel`):** bind a
  `DataFrame` via `dag_studio(state, df)` or upload a CSV (refusing silent
  `Missing` → `Float64` coercion), and test every d-separation implied by the
  active DAG with Fisher-z partial-correlation tests and Benjamini–Hochberg FDR
  adjustment.
- **Certified estimation (`estimate_from_workbench`):** launch reproducible
  `CausalTargeted.jl` LMTP estimation gated by valid identification
  certificates, surfacing `screen_feasible_additive_shifts` relative-ESS
  positivity warnings and exporting runnable Julia code.

## Phase 4 — Offline Book Widgets, Shared Rooms & Agent Protocol (implemented in `CausalWorkbench.jl`)

- **Zero-server Quarto widgets (`export_quarto_widget`, `write_quarto_widget`):**
  export self-contained, zero-CDN HTML/SVG/JS widgets with precomputed
  unrollings and sparklines for offline chapters of *Causal Dynamics of Complex
  Systems*.
- **Live multi-editor rooms (`dag_studio(state; share = :funnel | :serve | :local)`):**
  collaborative browser rooms over Tailscale HTTPS with token authentication and
  optional state persistence.
- **Agent-native command bus (`WorkbenchAgentSession`, `serve_mcp_stdio`):**
  exposes 16 validated graph, identification, temporal, simulation,
  falsification, and estimation tools over local stdio JSON-RPC 2.0 / MCP so
  human and AI collaborators edit the same auditable [`DAGState`](@ref).
