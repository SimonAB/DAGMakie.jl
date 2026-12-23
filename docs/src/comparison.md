# How DAGMakie compares

DAGMakie.jl edits causal graphs and draws causal DAGs, mixed graphs, and related
diagrams with Makie. Upstream packages provide identification and estimation.
[CausalDynamics.jl](https://simonab.github.io/CausalDynamics.jl/dev/) ·
[CausalInference.jl](https://github.com/mschauer/CausalInference.jl) ·
[CausalTargeted.jl](https://simonab.github.io/CausalTargeted.jl/dev/)

Closest R tools are [ggdag](https://cran.r-project.org/package=ggdag) and
[dagitty](https://cran.r-project.org/package=dagitty) plots. In Python, people
typically glue networkx, matplotlib, graphviz, or
[CausalGraphicalModels](https://github.com/ijmbarr/causalgraphicalmodels).

**Choose DAGMakie when** you want layered causal themes, bidirected confounding,
path highlighting, time-indexed layouts, or SWIG / DiD visual grammar in the
same Makie stack as SciML and book figures.

**Prefer ggdag / dagitty when** your analysis is already tidyverse-centric or a
one-off ggplot is enough. For interactive browser editing in Julia, use
[`dag_studio`](@ref) (with [CausalWorkbench.jl](https://simonab.github.io/CausalWorkbench.jl/dev/)
for temporal unrolling, simulation, data falsification, and shared rooms).

Stack overview:
[ECOSYSTEM_COMPARISON.md](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/ECOSYSTEM_COMPARISON.md).

```mermaid
flowchart LR
  subgraph juliaStack [Julia_typed_pipeline]
    G[Graph_CDM] --> ID[identify_certificate]
    ID --> SIM[simulate_counterfactual]
    ID --> EST[LMTP_mediation]
    ID --> PLOT[DAGMakie]
    SIM --> EST
  end
```

## Legend

| Mark | Meaning |
|------|---------|
| `Yes` | First-class, documented |
| `Partial` | Possible with glue or a limited API |
| `—` | Not in that package’s usual scope |
| `Unique` | Strong differentiator here |

## Versus R and Python (DAG visualisation)

| Capability | DAGMakie | R | Python |
|------------|----------|---|--------|
| Layered causal DAG plot | Yes | Yes (ggdag, dagitty) | Partial (networkx / graphviz / CGMs) |
| Bidirected confounding arcs | Yes | Yes (ggdag / dagitty) | Partial |
| Path / adjustment / d-sep highlight | Yes (± CausalInference) | Yes (ggdag + dagitty) | Partial (DoWhy / CGMs) |
| Smart / dagitty-like ancestor colouring | Yes (`color_by=:ancestors`) | Yes (dagitty) | Partial |
| Display-only `do(·)` comparison figures | Yes | Partial (custom) | Partial (custom) |
| Time-indexed / unrolled layouts | Yes | Partial (custom ggplot) | Partial (custom) |
| SWIG / DiD / IDAG visual grammar | Unique | Partial (custom) | Partial (custom) |
| Same Makie stack as SciML figures | Unique | — | — |
| Graph GUI / interactive editor | Yes (`dag_studio`; extended by `CausalWorkbench.jl`) | Yes (dagitty web) | Partial |

## Julia neighbours

| Package | Role |
|---------|------|
| [GraphMakie.jl](https://github.com/MakieOrg/GraphMakie.jl) | General graph plotting backend |
| [CausalWorkbench.jl](https://simonab.github.io/CausalWorkbench.jl/dev/) | Interactive browser workbench extending `dag_studio` with temporal unrolling, shared-`U` simulation, data falsification, certified LMTP, Quarto widgets, Tailscale rooms, and MCP |
| [CausalDynamics.jl](https://simonab.github.io/CausalDynamics.jl/dev/) | Identification sets and `TemporalUnrolling` consumed by plot helpers ([comparison](https://simonab.github.io/CausalDynamics.jl/dev/comparison/)) |
| [CausalTargeted.jl](https://simonab.github.io/CausalTargeted.jl/dev/) | Continuous MTP / LMTP estimation (not plotted here) ([comparison](https://simonab.github.io/CausalTargeted.jl/dev/comparison/)) |
| [CausalMediation.jl](https://simonab.github.io/CausalMediation.jl/dev/) | Interventional, natural, organic, and controlled direct mediation (not plotted here) ([comparison](https://simonab.github.io/CausalMediation.jl/dev/comparison/)) |

## What is distinctive here

- **Causal diagram defaults** — muted role colours, node roles, bidirected geometry
- **Visual grammar** — IDAG effect-measure nodes and DiD SWIG layouts
  ([guide](guide/visual_grammar.md))
- **Pipeline fit** — figures sit next to SciML and Documenter `@example` chunks
  without leaving Julia
- **Editable graph state & studio** — `DAGState` command bus and optional
  Bonito `dag_studio`, extensible via `CausalWorkbench.jl`

## What is deliberately absent

Identification algorithms, dynamical simulation, and statistical estimation.
Pass sets into `dagplot_*`, load `CausalInference` / `CausalDynamics` when the
plot should compute highlighting, or load `CausalWorkbench` to add temporal
unrolling, simulation, falsification, and estimation panels to `dag_studio`.
See [Causal analysis](guide/causal.md) and [Graph studio](guide/studio.md).

The [CDCS book](https://simonab.github.io/causal-dynamics-book/) uses these
figures in narrative context.
