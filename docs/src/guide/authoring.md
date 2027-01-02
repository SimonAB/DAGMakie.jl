## Graph authoring and interchange

```@meta
CurrentModule = DAGMakie
```

A graph declaration names variables and their directed relationships. DAGMakie
constructs the editable [`DAGState`](@ref), identifiers and software types.

### When to use `@dag` versus CausalDynamics `@scm`

| Need | Prefer | Why |
|------|--------|-----|
| Structure only: arrows, roles (`exposure`, `outcome`, …), identification plots, DAGitty / tldraw interchange | **`@dag`** (this package) | Builds an editable [`DAGState`](@ref). No structural equations. |
| Structure **and** mechanisms: simulate, intervene with `do(·)`, counterfactuals | **[`@scm`](https://simonab.github.io/CausalDynamics.jl/dev/api/scm/)** in CausalDynamics | Builds a named [`GraphSCM`](https://simonab.github.io/CausalDynamics.jl/dev/api/scm/) from `Name := …` assignments. |
| Quarto / notebook figure as the last chunk expression | [`dagfigure`](@ref) / `dagfigure_dsep` / `dagfigure_backdoor` / `dagfigure_do_comparison` | Returns only the Makie `Figure`. |
| Named identification on an authored state | `backdoor_adjustment_set(state)`, `d_separated(state, :X, :Y, :Z)` (with CausalDynamics loaded) | Uses labels / query roles; no integer indices. |

Rule of thumb: **draw and identify with `@dag`; generate data and intervene with `@scm`.** Prefer name-first helpers (`d_separated(scm, :X, :Y)`, `intervene(scm, Do(:H => 2.0))`, `dagfigure_do_comparison(scm, Do(:H))`) over extracting `.graph` and node indices.

```@example authoring
using DAGMakie

model = @dag begin
    habitat → grazing → recruitment
    habitat → recruitment
    exposure = grazing
    outcome = recruitment
end

inspect_model(model)
```

The arrows declare a proposed causal graph. They do not establish causation
from data. Latent variables, temporal support, onset and executable mechanisms
require scientific declarations. These are not inferred from names or glyphs.
The macro accepts a restricted declaration language and does not evaluate
arbitrary Julia expressions.

Bare names and literal strings name variables. Both `→` and `->` form chains.
Bidirected confounding arcs inside `@dag begin … end` use Unicode `↔`, ASCII
`<-->` (a real Julia operator), or `bidirected(X, Y)`. DAGitty's three-character
`<->` is **not** valid Julia syntax; paste it via `@dag """ … """` (rewritten to
`↔`) or use [`from_dagitty`](@ref). Prefer the block form for ordinary
authoring. `exposure`, `outcome`, `conditioning`, `latent` and `intervention_preview` assign
roles to variables already introduced by an arrow or standalone declaration. A
tuple or vector assigns several variables to a role. `estimand` sets the target
estimand (`:total`, `:direct`, or `:indirect`; defaults to `:total`). Repeated
edges and cycles are rejected. Bidirected arcs must stay binary (not mixed into
a directed chain) and cannot be time-indexed.

```julia
confounded = @dag begin
    X → Y
    X ↔ Y          # or: X <--> Y
    exposure = X
    outcome = Y
end
```

Time-indexed endpoints write discrete-time structure in SSM form without
inferring node support from the labels:

```julia
feedback = @dag begin
    R(t) → H(t) → S(t)
    R(t) → S(t)
    H(t) → H(t+1)
    S(t) → S(t+1)
    S(t) → H(t+1)
    exposure = H
    outcome = S
end
```

`H(t) → S(t)` stores `lag = 0`; `S(t) → H(t+1)` stores `lag = 1` and upgrades
`graph_kind` to `:digraph`. Use `t`, `t+k`, or `t-k` with an integer literal
`k`. Node `temporal_support`, `value_representation` and `referent_id` remain
explicit scientific declarations via [`SetNodeMetadata`](@ref) (or `AddNode`
metadata). Mechanisms still belong in CausalDynamics `@scm`.

The same state can be passed directly to `dag_studio(model)` after loading
Bonito. Loading CausalWorkbench adds its workbench panels to that entry point;
see the [CausalWorkbench guide](https://simonab.github.io/CausalWorkbench.jl/dev/).

### Reuse one model for plotting, analysis and editing

The authored state can be plotted directly, so labels and exposure/outcome
roles need not be recreated as positional arrays:

```@example authoring
using CairoMakie
dagfigure(model; label_position = :inner)
```

With CausalDynamics loaded, d-separation, backdoor adjustment and identification
accept the state directly and use its labels and query roles:

```julia
using CausalDynamics
backdoor_adjustment_set(model)            # Set([:habitat])
d_separated(model, :grazing, :recruitment, :habitat)
certificate = identify(model)             # total effect of exposure on outcome
```

Use these named methods for static graphs: they do not turn lags into
time-indexed vertices, so use the CausalDynamics temporal APIs for temporal
structure. CausalDynamics releases before 0.10.5 also omit bidirected (`↔`) arcs and
ignore the `latent` role; with those releases, use the named methods for fully
observed graphs only.

[`derive_graph`](@ref) returns the `Graphs.jl` graph and identifier-to-vertex map
for functions that need integer vertices. That graph carries no latent or
measurement metadata.

After loading Bonito, `dag_studio(model)` edits the same state. Loading
CausalWorkbench adds temporal, simulation and data panels. A model containing
only arrows does not thereby acquire scientifically specified mechanisms.
Use executable assignments or explicit mechanism metadata before interpreting
simulated interventions; use an exact-unrolling adapter when the analysis
already defines its time-indexed graph.

The [adjustment tutorial](https://simonab.github.io/CausalDynamics.jl/dev/tutorial-adjustment/)
and [policy tutorial](https://simonab.github.io/CausalTargeted.jl/dev/tutorial-policy/)
apply this sequence to biological questions. The
[workbench tutorial](https://simonab.github.io/CausalWorkbench.jl/dev/tutorial-temporal/)
adds mechanisms and compares live exploration with a static export.

### Inspecting the model

[`inspect_model`](@ref) returns structured information that humans and agents
can read from the same state. Current values and software defaults are distinct
from a history of how the model was authored. Existing `DAGState` values do not
retain complete declaration provenance; inspection must not reconstruct it.

### Julia Graph code

[`to_julia_code`](@ref) with `target=:dag` reprints an editable state as the same
`@dag begin … end` declaration used for structure and query roles. For example,
a trajectory graph can retain its directed graph semantics even when no edge
has a positive lag.

```@example authoring
trajectory = @dag begin
    graph_kind = :digraph
    A(t) → B(t)
    exposure = A
    outcome = B
end
apply_command!(trajectory, SetNodeMetadata(NodeID("A"),
    Dict(:value_representation => :trajectory)))
source = to_julia_code(trajectory; target=:dag)
@assert to_julia_code(from_julia_code(source)) == to_julia_code(trajectory)
print(source)
```

The Julia drawer writes node attributes with `SetNodeMetadata` and positions
with [`MoveNode`](@ref) after the declaration, and keeps `estimand` (`:total`,
`:direct`, `:indirect`) and `intervention_preview` inside `@dag` so Graph
Studio stays in clean `@dag` syntax across all studio switches. It uses the
full command form (`target=:dagmakie`) only for features outside `@dag`, such as
edge metadata, distinct identifiers and labels, or specialised node types.
[`from_julia_code`](@ref) reads both forms.

### DAGitty

[`from_dagitty`](@ref) and [`to_dagitty`](@ref) exchange the causal graph using
the [DAGitty textual syntax](https://www.dagitty.net/manual-3.x.pdf).
The syntax and causal analysis software are described by
[Textor et al. (2016)](https://doi.org/10.1093/ije/dyw341).

```@example authoring
portable = to_dagitty(model)
restored = from_dagitty(portable)
inspect_model(restored)
```

DAGitty exchange covers supported graph edges, variable roles and coordinates.
CDCS mechanism definitions and temporal declarations need richer storage.
Use the original Julia model for executable simulation and temporal unfolding.
`to_dagitty(model; strict=true)` rejects omitted metadata, intervention previews
and non-total estimands; the default warns about these omissions. Positive
lags and non-DAG graph kinds are rejected in both modes. Unrecognised imported
node attributes and edge styling are not retained.

### tldraw

[`to_tldraw`](@ref) produces JSON-serialisable native records, including editable
nodes, arrows and endpoint bindings. [`from_tldraw`](@ref) reads the tagged
causal records back into `DAGState`. Unrelated canvas annotations remain outside
the causal graph. This adapter requires no browser or JSON package for its
dictionary-based interface.

```@example authoring
records = to_tldraw(model)
canvas_model = from_tldraw(records)
inspect_model(canvas_model)
```

The record adapter is distinct from a complete saved editor snapshot. To place
exported records in an existing tldraw editor, use its store API; native document
persistence also contains schema and session information. See the upstream
[store](https://tldraw.dev/docs/store),
[persistence](https://tldraw.dev/docs/persistence) and
[shape metadata](https://tldraw.dev/docs/shapes) documentation.

Metadata retains stable identities and CDCS attributes while visible labels and
positions remain editable. This preserves declarations; it does not make
tldraw an identification or simulation engine. Live editor synchronisation is
outside this record adapter.

Native records have been validated against `@tldraw/tlschema` 5.7.0. Import
requires a tagged graph page and tagged causal shapes. Grouped or rotated graph
shapes, dangling bindings and arrowheads that disagree with the declared edge
type are rejected. Symbolic temporal metadata is supported by the safe literal
codec; concrete custom objects require a separate representation and are
rejected when they cannot be preserved.

### API

```@docs
@dag
inspect_model
from_tldraw
to_tldraw
```
