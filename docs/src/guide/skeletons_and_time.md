# Skeletons and time-indexed plots

Two layout helpers sit beside ordinary [`dagplot`](@ref): **undirected skeletons**
(CPDAG / PC-style output) and **time-indexed grids** for graphs unrolled over
occasions.

## Undirected skeletons

PC and related algorithms often return an undirected edge as a pair of opposing
arrows. Plotting both looks like a cycle; collapse them first with
[`digraph_skeleton`](@ref), or use [`dagplot_skeleton`](@ref) so arrowheads stay
off and edges use [`UNDIRECTED_EDGE_COLOR`](@ref).

```@example skeleton
using Graphs, DAGMakie, CairoMakie

# Opposing arcs encode an undirected edge between X and Y; Z → X is directed.
g = SimpleDiGraph(3)
add_edge!(g, 1, 2)  # X → Y
add_edge!(g, 2, 1)  # Y → X  (undirected {X,Y})
add_edge!(g, 3, 1)  # Z → X

labels = ["X", "Y", "Z"]
# Z above X so reciprocal X–Y arcs stay clear of Z.
layout = Point2f[Point2f(-1, 0), Point2f(1, 0), Point2f(-1, 1.2)]

fig = Figure(size = (720, 280))
ax1 = Axis(fig[1, 1], title = "Directed (misleading)")
ax2 = Axis(fig[1, 2], title = "Skeleton")
dagplot!(ax1, g; labels = labels, layout = layout)
dagplot!(ax2, digraph_skeleton(g); labels = labels, layout = layout)
fig
```

One-liner when you only need the skeleton figure:

```@example skeleton
fig, ax, p = dagplot_skeleton(g; labels = labels, layout = layout)
fig
```

Passing an undirected `SimpleGraph` to [`dagplot`](@ref) / [`dagplot!`](@ref)
also suppresses arrowheads and applies the undirected edge colour.

## Relational graphs

CausalDynamics can ground a declared relational schema and skeleton to an
ordinary directed graph whose node labels retain `(entity type, instance,
attribute)` provenance. Plot that grounded graph with `dagplot` and pass those
labels explicitly. DAGMakie does not infer relational mechanisms, identify
effects across unseen skeletons, or decide whether a relation is causal; future
plate/grouping helpers remain display-only.

## Time-indexed unrolling

For a graph with `n_variables × n_times` nodes in CausalDynamics order (outer
loop over occasions, inner loop over variables), use
[`dagplot_time_indexed`](@ref). Columns run left→right in time; rows are
variables.

With `color_by = :ancestors` (or `:ancestors_temporal`), exposure and outcome
roles propagate across each variable row so later occasions of the same variable
keep treatment / outcome / ancestor colours ([#5](https://github.com/SimonAB/DAGMakie.jl/issues/5)).
Pass scalar node indices or `(variable_index, time_index)` tuples for
`exposure` and `outcome`.

```@example time-smart
using Graphs, DAGMakie, CairoMakie

# W, A, Y × two occasions (CausalDynamics unroll order).
# Vertex order follows first appearance, so declare each occasion in turn.
model = @dag begin
    W₁ → A₁
    W₁ → Y₁
    W₂ → A₂
    W₂ → Y₂
    A₁ → A₂
    A₁ → Y₂
end

fig, ax, p = dagplot_time_indexed(
    derive_graph(model).graph, 3, 2;
    labels = ["W₁", "A₁", "Y₁", "W₂", "A₂", "Y₂"],
    color_by = :ancestors,
    exposure = (2, 1),
    outcome = (3, 2),
    figure_size = (640, 260),
)
fig
```

For manual styling without the plot wrapper, use [`apply_node_type_styling`](@ref)
or [`temporal_role_styling`](@ref).

### Mixed temporal layout and glyphs

When an unrolled graph reuses a single node for a from-onset attribute as well
as pointwise state nodes, use [`dagplot_temporal`](@ref) with the graph's
explicit node keys. A pointwise key is `(variable, time)`; a reused node is
`(variable, nothing)` and is placed at its onset time. Markers follow
`value_representation`: only `:interval_summary` uses the rounded rectangle
under the package convention. Attributes, trajectories, and from-onset supports
remain circles unless you pass an explicit `node_marker`. Shape therefore never
encodes enduring identity or node count. Show referent identity with labelled
lanes or grouping, separately from causal arrows.

```@example mixed-temporal
using Graphs, DAGMakie, CairoMakie

keys = [(:diagnosis, 0), (:pasture, nothing), (:weight, 0), (:weight, 1)]
# Vertex order follows first appearance and must match `keys`.
model = @dag begin
    diagnosis₀ → pasture
    diagnosis₀ → weight₀
    pasture → weight₁
end

fig, ax, p = dagplot_temporal(
    derive_graph(model).graph,
    keys;
    onset_times = [0, 1, 0, 0],  # placement of the single-node key (:pasture, nothing)
    value_representations = [:state, :attribute, :state, :state],
    labels = ["diagnosis[0]", "pasture", "weight[0]", "weight[1]"],
    dx = 3.0,
)
fig
```

Spacing keywords `dx` and `dy` stretch columns and rows. For a
`TemporalUnrolling` from CausalDynamics.jl, prefer
`dagplot_temporal(unrolling)` after `using DAGMakie` (labels via
`temporal_node_label`; markers from `value_representation` / CausalDynamics
extension).

The display layer does not infer temporal provenance. When an auditable
distinction is needed, obtain records from CausalDynamics with
`temporal_edge_records(unrolling)` and inspect the `role` field. In
CausalDynamics, **declared `relation_kind`** (`:causal_influence`,
`:constitutive_persistence`, `:constitutive_dependence`, `:participation`) is the
sole input to `causal_projection`; **construction `temporal_edge_role`**
labels which supports a causal edge joins: `:onset_assignment` forms a
single-node attribute from a pointwise node, `:recurrent_influence` reuses a
single-node attribute at later times, `:pointwise_influence` connects pointwise
nodes, and `:causal_influence` connects two single-node keys (non-causal
declared `relation_kind` values are returned verbatim). Passing these records
to plotting code is display metadata; it must not create alias vertices, turn
an `:onset_assignment` edge into a constitutive constraint, or change the graph
used for identification. Prefer [`marker_for_value_representation`](@ref) when
representation is known. `do_surgery` on process/semantic `graph_kind` requires
`allow_non_causal=true` or an explicit causal projection.

## See also

- [Visual Grammar](visual_grammar.md) — DiD SWIGs and interaction IDAGs
- [Node Types & Styling](styling.md) — `EffectMeasure` / `SwigFixed` colours
- [Basic Plotting](basic.md) — `layout_mode` and general `dagplot` options
