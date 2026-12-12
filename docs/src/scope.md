# Scope & design boundaries

DAGMakie.jl owns causal diagrams, their editable state, and the commands
that validate changes to that state. Identification algorithms and
certificates belong to the causal packages. See also
[BOUNDARIES.md](https://github.com/SimonAB/DAGMakie.jl/blob/main/BOUNDARIES.md)
and the shared
[DESIGN_PRINCIPLES.md](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/DESIGN_PRINCIPLES.md).

## Ownership across the CDCS stack

| Package | Role | Boundary with DAGMakie |
|---------|------|------------------------|
| **DAGMakie.jl** (this package) | Causal diagram state and editing, import and export, figures, layouts, themes, edge routing, and base browser studio (`dag_studio`) | Core depends on `Graphs`, `Makie`, `GraphMakie`, `NetworkLayout`, and `PrecompileTools` |
| [CausalWorkbench.jl](https://simonab.github.io/CausalWorkbench.jl/dev/) | Interactive browser workbench extending `dag_studio(...)` with temporal unrolling, executable dynamics, data falsification, certified LMTP, Quarto widgets, Tailscale rooms, and MCP | Mounts `DAGMakie`'s `DAGState` and SVG studio; keeps dynamical/estimation dependencies out of `DAGMakie` |
| [CausalDynamics.jl](https://simonab.github.io/CausalDynamics.jl/dev/) | Structural graphs, `identify` certificates, `TemporalUnrolling`, SCM/CDM simulation | Optional certificate adapter for editable graphs. Supplies temporal plots via its own DAGMakie extension |
| [CausalInference.jl](https://github.com/mschauer/CausalInference.jl) | d-separation and adjustment-set search | Optional adapter for editable graph queries and highlighting |
| [CausalTargeted.jl](https://simonab.github.io/CausalTargeted.jl/dev/) / [CausalMediation.jl](https://simonab.github.io/CausalMediation.jl/dev/) | LMTP, Super Learner, Bayesian g-computation, and mediation EIF estimation | Out of scope here; stress notebooks call `dagplot` for figures only |

## What is in scope

- **Reproducible editing:** stable node identifiers, validated commands,
  undo and redo, and explicit coordinates shared with publication figures.
- **Browser studio:** the optional Bonito extension connects the SVG view and
  code drawer to the Julia command bus.
- **Layered & SCC-aware layouts:** deterministic layered layout for acyclic
  graphs, SCC-aware layout with curved feedback overlays for cyclic graphs, and
  `NetworkLayout` fallbacks.
- **Temporal & skeleton layouts:** [`dagplot_time_indexed`](@ref),
  [`dagplot_temporal`](@ref), and [`dagplot_skeleton`](@ref). Temporal glyphs
  read declared `value_representation` (`:interval_summary` only uses rounded
  rectangles); support and referent identity are never inferred from shape.
- **Causal conventions & visual grammar:** observed vs latent styling,
  bidirected confounding (`MixedGraph`), dagitty-style `color_by` role
  colouring, display-only `do(·)` surgery (`do_surgery`, `dagplot_do`),
  interaction IDAGs, and DiD SWIGs.

## What is out of scope

- Computing adjustment sets, d-separation, or `identify` in core (belongs in
  `CausalInference.jl` / `CausalDynamics.jl`).
- Statistical estimation, Super Learner, LMTP, or mediation EIF.
- Cohort data, registries, or hierarchical model fitting.
- Inventing ontology from glyphs or layout (`:occasion` / `:enduring` belong in
  book prose and `CausalDynamics.ReferentSpec`; node count follows
  `temporal_support` + `graph_kind`).
- Hard dependency on `CausalDynamics`, `CausalInference`, or Graphviz (`dot`).
- Interactive WebGL graph exploration for massive graphs (target scale is
  notebook- and publication-scale causal diagrams, roughly 5–200 labelled
  nodes).

## Validation checks

- **Geometry & API regressions:** `test/test_state.jl`, `test/test_layout.jl`,
  `test/test_temporal_layout.jl`, `test/test_auto_align.jl`,
  `test/test_highlighting.jl`, and `test/test_interventions.jl`.
- **Optional extension tests:** `test/test_causalinference_ext.jl`,
  `test/test_identification_query.jl`, and `test/test_studio_protocol.jl`.
- **Package QA:** Aqua.jl ambiguity and piracy checks in `test/test_aqua.jl`.
- **Optional timing budgets:** set `DAGMAKIE_PERF=1` when running the test
  suite (`test/test_perf.jl`), or run the manual timing gallery via
  `julia --project=. test/benchmark_layouts.jl`.
