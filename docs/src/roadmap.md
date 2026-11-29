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

## Phase 2 — Time-Scrubber & Executable Dynamics (planned, `CausalWorkbench.jl`)

Higher-level dynamical and estimation layers will live in a companion
`CausalWorkbench.jl` package mounting `DAGMakie`'s canvas and command bus,
keeping `DAGMakie.jl` free of SciML and PPL dependencies.

- **Interactive temporal unrolling:** expose `CausalDynamics.jl` orthogonal
  temporal fields (`temporal_support`, `value_representation`,
  `ReferentSpec`, edge lags) with a horizon scrubber animating rolled feedback
  graphs into time-indexed slices.
- **Executable mechanisms & on-node sparklines:** attach `CausalDynamics`
  SCM/CDM and SciML ODE/SDE mechanisms to node metadata, rendering live
  Tufte-style marginal/trajectory sparklines (observational, interventional,
  counterfactual) and unit-level abduction–action–prediction trajectories.

## Phase 3 — Data Falsification & Semiparametric Estimation (planned, `CausalWorkbench.jl`)

- **Testable-implication falsification:** drop in a CSV/DataFrame, map columns
  to `NodeID`s (refusing silent `Missing` coercion), and test every
  d-separation implied by the active DAG, highlighting violated pairs on the
  canvas.
- **Certified estimation:** launch reproducible `CausalTargeted.jl` (LMTP,
  Super Learner, MSM) and `CausalMediation.jl` (EIF, `moc`) plans gated by
  valid `IdentificationResult` certificates, surfacing positivity warnings
  directly on offending nodes.

## Phase 4 — Offline Book Widgets & Agent Protocol (planned, `CausalWorkbench.jl`)

- **Zero-server Quarto widgets:** export self-contained HTML/SVG widgets with
  precomputed certificates and trajectory grids for online chapters of
  *Causal Dynamics of Complex Systems*.
- **Agent-native command bus:** expose the validated command bus over local
  JSON-RPC / MCP so human and AI collaborators edit the same auditable
  [`DAGState`](@ref).
