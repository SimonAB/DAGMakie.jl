## Package boundaries

**Design principles:** [DESIGN.md](DESIGN.md) · [shared](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/DESIGN_PRINCIPLES.md)

### DAGMakie.jl (this package)

- Causal DAG / digraph / mixed-graph figures on Makie + GraphMakie
- Layouts (`dagplot`, layered, time-indexed, temporal key layout), themes, edge routing
- Display conventions: latents, bidirected confounding, path / role highlighting, display-only `do(·)` surgery
- Temporal glyphs from declared `value_representation` (rounded only for `:interval_summary`); support and referent identity are never inferred from shape
- Editable `DAGState` with stable node IDs, validated commands and undo/redo
- DAGitty import and export, and reproducible Julia code generation
- Simple declarative authoring and tagged tldraw record interchange through
  the existing `DAGState`; scientific assumptions remain explicit
- Optional Bonito SVG studio and CausalInference / CausalDynamics adapters, as
  specified in the [Causal Workbench RFC](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/CAUSAL_WORKBENCH_RFC.md)

### CausalWorkbench.jl

- Interactive browser workbench extending `DAGMakie.dag_studio(...)` via multiple dispatch
- Mounts `DAGMakie`'s `DAGState` and SVG studio alongside temporal unrolling, executable shared-`U` simulation, data falsification, certified LMTP estimation, offline Quarto widgets, Tailscale shared rooms, and JSON-RPC/MCP tools
- Keeps dynamical, estimation, and networking dependencies out of `DAGMakie.jl`

### CausalDynamics.jl

- Graphs, identification certificates, temporal unrolling, CDM simulation
- Supplies `TemporalUnrolling` / node specs for `dagplot_temporal`; DAGMakie does not own those types

### CausalTargeted.jl / CausalMediation.jl

- Estimation and mediation engines; stress notebooks may call `dagplot` for figures only

### Out of scope

- Computing adjustment sets, d-separation, or `identify` in core (belongs in CausalInference / CausalDynamics)
- SciML simulation and executable interventions
- Estimation, Super Learner, LMTP, mediation EIF and Bayesian inference
- Cohort data, registries and hierarchical model fitting
- Inventing ontology from glyphs or layout (occasion / enduring stay book prose; node count follows Dynamics support + `graph_kind`)
- Hard dependency on CausalDynamics for basic `dagplot` / `dagplot!`
