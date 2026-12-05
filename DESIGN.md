## DAGMakie.jl design principles

DAGMakie provides editable causal graphs and publication figures on
GraphMakie and Makie. Optional extensions connect the editable graph to
browser editing and upstream identification.

See the [shared design principles](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/DESIGN_PRINCIPLES.md)
and the [Causal Workbench RFC](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/CAUSAL_WORKBENCH_RFC.md).

### Role in the stack

```
Julia commands  →  DAGState  →  dagplot / optional studio / code export
IdentificationResult  →  plot_identification_result  →  Figure
```

Identification algorithms live in CausalDynamics and CausalInference.
Their optional adapters translate editable graphs into upstream inputs and
return certificates for the display.

### Graph state and commands

- `DAGState` stores semantics, positions and query roles separately and keys
  them by stable `NodeID`s. The integer-indexed graph is derived on demand.
- Commands validate against the current revision, reject invalid edits
  atomically and track undo/redo. Coordinate edits leave the semantic revision
  intact.
- Julia and DAGitty exports make the graph reproducible. The Bonito extension
  is a client of the same command bus as Julia callers.
- Simple authoring infers software bookkeeping only. Model inspection exposes
  the same state to humans and agents without inventing declaration provenance.
  Tagged tldraw records preserve graph identities and editable geometry;
  unsupported metadata must be reported rather than discarded silently.
- Coordinates are stored as Cartesian pairs. The SVG viewport converts its
  downward screen axis at the view boundary. Makie receives positions in
  derived vertex order and uses its usual `Point2f` representation.

### Package-specific principles

#### Julia native graphics

- Build on the registry **Makie** and **GraphMakie** packages; keep causal-specific visual behaviour in DAGMakie.
- Use `dagplot!`, style presets and convenience constructors for static
  figures. Default to SVG-friendly output for HTML book builds.

#### Causal diagram conventions

- **Dashed outlines** for latent states in state-space diagrams; solid for observed and exogenous noise (see book `.cursorrules`).
- **Layered DAG layout** for acyclic graphs; **SCC-aware** routing for feedback.
- **Time-indexed layout** (`time_indexed_layout` / `dagplot_time_indexed`) for rectangular unrolled temporal DAGs (column = time index, row = variable). With `color_by`, exposure / outcome / ancestor roles propagate across each variable row (issue #5).
- **Mixed temporal layout** (`temporal_layout` / `dagplot_temporal` / `interval_summary_node_marker`): pointwise and from-onset nodes default to circles; rounded rectangles denote `:interval_summary` only. CausalDynamics `dagplot_temporal(unrolling)` supplies keys and representations from `TemporalNodeSpec`.
- **Undirected skeletons** (`digraph_skeleton` / `dagplot_skeleton`) for CPDAG-style
  PC displays; undirected `SimpleGraph` inputs skip directed SCC logic and suppress
  arrowheads with a dedicated stroke colour.
- Node roles (treatment, outcome, latent) are **styling hints**, not identification claims.
- **Default label placement** is `:outer` (compact nodes, external auto-aligned labels); `:inner` + fitted markers is opt in.
- **Plate / nested-unit layout** (when added) is display-only for CausalDynamics
  hierarchical DAG unrolls; DAGMakie does not own generative nesting or estimation.
- **Visual grammar** (interactions / DiD): IDAG effect-measure nodes, dash-dot
  modifier annotations, and SWIG fixed halves are display-only; see
  `docs/src/guide/visual_grammar.md`.
- **Dagitty-style colouring** (`color_by=`, `exposure=`, `outcome=`): ancestor
  roles may use Graphs alone; adjustment emphasis prefers CausalInference via
  the optional extension.

#### Lean and optional

- Core plotting uses Graphs, Makie and GraphMakie with existing layout and
  re-export dependencies.
- Browser editing and upstream identification load through package extensions.
- Keep load time low for users who only need a static figure.

#### Composable with the ecosystem

- Accept standard **`Graphs.jl`** objects and label vectors; do not require a custom graph type.
- **`plot_identification_result`** should accept **`IdentificationResult`** without mutating it.
- Book chunks: separate **computation** and **`-viz`** chunks; DAGMakie figures echo variables from prior chunks.

#### Publication defaults

- Sensible academic defaults: minimal chrome, readable fonts, steel-blue nodes, outer labels by default (`label_position=:inner` for in-node text).
- Themes (**default**, **minimal**, **bold**, **presentation**) are data, not one-off magic numbers scattered through call sites.

#### Scope limits

- Estimation, Bayesian inference, SciML simulation, registry I/O and
  hierarchical model fitting belong in their respective packages.
- Whitehead glossary terms in export names or manuals. Occasion / enduring /
  constitutive / influence may appear when they display CausalDynamics roles;
  they must not invent a second ontology.
- Hard dependency on CausalDynamics for basic `dagplot!` usage.
- Plate / nested-unit **layout** may visualise CausalDynamics
  `unroll_hierarchical_dag` graphs; it must not invent generative nesting.

### Adding a feature

1. Place edits and display behaviour in DAGMakie. Place adjustment-set
   algorithms in an upstream identification package.
2. Prefer **keyword options** and theme keys over new global state.
3. Add a doc example with **`CairoMakie`** and a saved image under `docs/images/` when the visual is novel.
4. Test layout/rendering smoke tests where feasible; avoid brittle pixel comparisons.
5. Respect **Makie/GraphMakie version pins** documented in the CDCS `AGENTS.md` when changing behaviour the book relies on.
