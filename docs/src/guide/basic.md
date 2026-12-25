# Basic Plotting

Core plotting entry points and customisation options. `dagplot` accepts both
editable [`DAGState`](@ref) models authored with [`@dag`](@ref) and raw
`Graphs.SimpleDiGraph` / convenience-constructor graphs.

```@example basic
using DAGMakie, CairoMakie

# Classic confounding triangle: Z → X → Y, Z → Y
model = @dag begin
    Z → X → Y
    Z → Y
end
nothing # hide
```

A `DAGState` supplies its own labels and stored node positions. It therefore
ignores `layout` and `layout_mode`; move nodes with [`MoveNode`](@ref), or plot
the underlying `Graphs.jl` graph to use another layout (see [Layout](@ref basic-layout)).

## The `dagplot` Function

The main entry point is `dagplot`, which creates a new figure:

```julia
fig, ax, p = dagplot(model; kwargs...)
```

For plotting into an existing axis, use `dagplot!`:

```julia
p = dagplot!(ax, model; kwargs...)
```

## Node Customisation

### Size and Colour

By default, `label_position = :outer` draws compact white nodes
([`OUTER_LABEL_NODE_SIZE`](@ref)) with dark external labels
([`OUTER_LABEL_COLOR`](@ref)). For **in-node labels**, pass
`label_position = :inner` (markers fit label width by default; pass
`node_size = …` or `fit_node_size_to_labels = false` to override), and adjust
`nlabels_color` when you choose dark node fills:

```@example basic
fig, ax, p = dagplot(model;
    label_position = :inner,
    node_size = 34,
    node_color = [:goldenrod, :seagreen, :steelblue],
    nlabels_color = :white,
)
fig
```

### Outline Styling

```@example basic
fig, ax, p = dagplot(model;
    node_strokewidth = 2.0,
    node_strokecolor = :black,
)
fig
```

## Edge Customisation

```@example basic
fig, ax, p = dagplot(model;
    edge_color = :gray,
    edge_width = 1.5,
    arrow_size = 12,
    arrow_shift = :end,
)
fig
```

## Label Customisation

### Basic Labels

By default, `label_position = :outer` places dark labels outside compact nodes
in the largest angular gap. For **in-node** labels, pass
`label_position = :inner` (which centres the text in 34-pixel nodes); for
manual external placement without auto-alignment, pass `label_position = :inner`
with a positive `nlabels_distance` **and** a non-centred `nlabels_align`:
GraphMakie offsets along the align direction, so `(:center, :center)` leaves the
pixel offset at zero and the text stays inside the marker. Prefer black text off
the fill:

```@example basic
fig = Figure(size = (720, 280))
ax1 = Axis(fig[1, 1], title = "In-node (:inner)")
ax2 = Axis(fig[1, 2], title = "Manual external align")
dagplot!(ax1, model;
    label_position = :inner,
    nlabels_fontsize = 16,
    nlabels_distance = 0,
)
dagplot!(ax2, model;
    label_position = :inner,
    nlabels_color = :black,
    nlabels_distance = 12,
    # (:center, :bottom) anchors the bottom of the text, so labels sit above
    nlabels_align = (:center, :bottom),
)
fig
```

### Label Alignment

`nlabels_align` is the Makie **text-box anchor** (passed through GraphMakie), not
“put the label on this side of the node”. The named side is which edge of the
**label** sits on the anchor point, so the node ends up on that side of the
label:

| `nlabels_align` | Anchor meaning | Label ends up… |
|-----------------|----------------|----------------|
| `(:left, :center)` | left edge of text on point | **right** of the node |
| `(:right, :center)` | right edge of text on point | **left** of the node |
| `(:center, :bottom)` | bottom of text on point | **above** the node |
| `(:center, :top)` | top of text on point | **below** the node |

With a positive `nlabels_distance`, GraphMakie also shifts the anchor along the
same direction (so `(:left, :center)` both left-anchors and nudges east).

By default labels sit **outside** the node in the largest angular gap
(`label_position = :outer`): compact markers ([`OUTER_LABEL_NODE_SIZE`](@ref)),
dark text, and auto-aligned anchors. Pass `label_position = :inner` for in-node
labels; marker size follows each label by default (short names stay round;
wider ones become ovals):

```@example basic-fit
using DAGMakie, CairoMakie

named = @dag begin
    nutrition → X → Y
    nutrition → Y
end
fig, ax, p = dagplot(named; label_position = :inner)
fig
```

Manual anchors (typically with a positive `nlabels_distance` when labels sit
outside the fill). Panel titles show where the **label** appears relative
to the node:

```@example basic
fig = Figure(size = (720, 280))
ax1 = Axis(fig[1, 1], title = "(:right, :bottom) → label NW of node")
ax2 = Axis(fig[1, 2], title = "Per-node anchors")
dagplot!(ax1, model;
    label_position = :inner,
    nlabels_distance = 12,
    nlabels_color = :black,
    nlabels_align = (:right, :bottom),
)
dagplot!(ax2, model;
    label_position = :inner,
    nlabels_distance = 12,
    nlabels_color = :black,
    # Z right-anchored → label west; X top-anchored → label south; Y left-anchored → label east
    nlabels_align = [(:right, :center), (:center, :top), (:left, :center)],
)
fig
```

## [Layout](@id basic-layout)

DAGMakie now defaults to an automatic layout strategy:

- `layout_mode = :auto` chooses a deterministic layered layout for acyclic graphs
- `layout_mode = :cyclic` uses an SCC-aware layout with curved feedback edges
- `layout_mode = :spring` falls back to a force-directed layout
- `layout = ...` still accepts explicit node positions or a `NetworkLayout.jl` layout object
- Within-layer `node_gap` defaults to `2.6` for `label_position=:inner` and `1.8` for
  `:outer` (override with `node_gap=…`)
- Edges are **straight by default**; curve forks or skip chords with `:curved`,
  `CurvedEdge()`, or a bow fraction (`long_edge_routing = :quadratic` when curved)
- Per-edge overrides: `edge_routing = Dict((1, 4) => :curved, (1, 5) => CurvedEdge(bow = 0.28))`
  (`:straight`, `:curved`, a bow fraction, or `CurvedEdge(distance=…)` for bend angle)
- Comparison / intervention helpers reuse a shared [`DAGLayoutResult`](@ref) so panels do not jump

### Robustness & routing defaults

DAGMakie targets notebook- and publication-scale causal diagrams (roughly
5–200 labelled nodes) that read closer to Graphviz `dot` / `dagitty` than to a
generic spring layout:

- **Curved edge styles:** `long_edge_routing` defaults to `:quadratic` Bézier
  samples for bowed edges; alternatives include `:natural_cubic`, `:none`,
  `:rounded`, `:tangents`, and `:curve_distance`.
- **Feedback & bidirected arcs:** feedback edges inside an SCC use curved
  overlays with boundary-aware arrowheads; bidirected confounding arcs are
  clipped to node markers.
- **Label-aware axis limits:** computed bounds include markers, labels, and
  overlay waypoints so external labels and curves are not clipped.
- **Highlight precedence:** [`HighlightSpec`](@ref) uses **first listing wins**
  when the same node or edge appears in multiple layers (list exposure /
  outcome / adjustment styling before path colours).

For CPDAG skeletons and occasion×variable grids, see
[Skeletons & Time](skeletons_and_time.md) (`dagplot_skeleton`,
`dagplot_time_indexed`).

The examples below plot the underlying graph, so that the layout can change:

```@example basic
g = derive_graph(model).graph
labels = ["Z", "X", "Y"]  # declaration order
nothing # hide
```

You can still use `NetworkLayout.jl` directly when you want a force-directed layout:

```@example basic
fig, ax, p = dagplot(g, labels = labels, layout_mode = :spring)
fig
```

```@example basic
using NetworkLayout

fig = Figure(size = (720, 280))
ax1 = Axis(fig[1, 1], title = "Spring()")
ax2 = Axis(fig[1, 2], title = "Stress()")
dagplot!(ax1, g; labels = labels, layout = Spring())
dagplot!(ax2, g; labels = labels, layout = Stress())
fig
```

## Figure Size

```@example basic
fig, ax, p = dagplot(model;
    figure_size = (480, 320),    # Width × Height in pixels
)
fig
```

## Structural edge labels (LaTeX)

GraphMakie `elabels` pass through `dagplot` / `dagplot!`. Use
[`structural_edge_labels`](@ref) to annotate edges with linear-SCM structural
weights from a matrix ``B`` (with ``B_{ij}`` the parameter on ``j \to i``), or with
short TeX fragments of a mechanism, optionally as Makie `LaTeXString`s.
A non-zero diagonal is treated as a self-loop: by default
`structural_edge_labels` adds any missing `i → i` edges on `g` before labelling
(layout still treats the loopless core as a DAG). Prefer a dedicated copy of
the graph if later chunks must keep the original edge set:

```@example basic
B = [
    0.0  0.0  0.0;
    0.8  0.0  0.0;
    0.5  1.2  3.0;
]
g_loop = derive_graph(model).graph  # gains a Y → Y self-loop below
fig, ax, p = dagplot(g_loop;
    labels = labels,
    elabels = structural_edge_labels(g_loop, B; digits = 1),  # adds Y → Y
    elabels_fontsize = 14,
    elabels_distance = 12,
    elabels_rotation = 0,   # keep maths upright
)
fig
```

Custom TeX on edges (still one label per `Graphs.edges(g)` entry):

```@example basic
fig, ax, p = dagplot(model;
    elabels = structural_edge_labels(
        g,
        ["\\beta_{ZX}", "\\beta_{ZY}", "\\beta_{XY}"];
        latex = true,
    ),
    elabels_fontsize = 14,
    elabels_distance = 12,
    elabels_rotation = 0,
    padding = 0.45,
)
fig
```

## Signed edge terminals

Use `edge_weights` when a diagram should distinguish an explicitly declared
inhibitory mechanism from an ordinary directed mechanism. Negative values draw
an inhibitory `-|` terminal; non-negative values retain the usual arrowhead.
The values are display metadata: DAGMakie does not infer a mechanism sign from
the graph or from an edge label.

Pass either one value per `Graphs.edges(g)` entry or the structural matrix ``B``
used by [`structural_edge_labels`](@ref):

```@example basic
B_signed = [
    0.0   0.0  0.0;
    0.8   0.0  0.0;
    0.5  -1.2  0.0;
]
fig, ax, p = dagplot(model;
    edge_weights = B_signed,
    elabels = structural_edge_labels(g, B_signed; digits = 1),
    elabels_rotation = 0,
    padding = 0.45,
)
fig
```

## Padding

Control spacing around the graph:

```@example basic
fig, ax, p = dagplot(model;
    padding = 0.15,              # 15% padding (fraction of range)
)
fig
```

## Reduced views (`dagplot_reduced`)

Use [`dagplot_reduced`](@ref) when you want a visual-only transitive reduction
of an acyclic graph (`transitive_reduction = true`), omitting directed edges
`u → v` that are already connected by another directed path of length ≥ 2 while
preserving any bidirected edges on a [`MixedGraph`](@ref). Because transitive
reduction drops direct causal links and is **not** causally equivalent, the plot
title appends `" (visual-only transitive reduction; not causally equivalent)"`
unless `warn_noncausal = false`.

```@example basic
fig, ax, p = dagplot_reduced(g;
    labels = labels,
    transitive_reduction = true,
)
fig
```

When `CausalDynamics.jl` is loaded, `CausalDynamicsDAGMakieExt` extends
`dagplot_reduced(::CausalGraph)` and `dagplot_reduced(::TemporalUnrolling)` with
`keep`, `groups`, `query`, and `allow_cycles`.

## Draw clustered units in plates

In a study with a shared site effect, draw a plate for each measured unit and
place the site variable above the plates. The arrows retain their usual
meaning. Plate membership arranges vertices visually and leaves the graph's
edges and statistical assumptions as supplied by the caller.

```@example
using DAGMakie, CairoMakie

model = @dag begin
    A₁ → Y₁
    A₂ → Y₂
    Site → Y₁
    Site → Y₂
end
group = [1, 1, 2, 2, nothing]  # vertex order: A₁, Y₁, A₂, Y₂, Site
fig, _, _ = dagplot_hierarchical(
    derive_graph(model).graph, group;
    labels = ["A₁", "Y₁", "A₂", "Y₂", "Site"],
    group_labels = Dict(1 => "Unit 1", 2 => "Unit 2"),
    plate_padding = 0.55,
)
fig
```

Use [`hierarchical_plate_layout`](@ref) to inspect positions and group bounds
directly. [`dagplot_hierarchical`](@ref) and [`dagplot_hierarchical!`](@ref)
also accept an authored [`DAGState`](@ref) directly (`dagplot_hierarchical(state,
groups; ...)`), with `groups` as a vertex-aligned vector or dictionary keyed by
vertex index, `NodeID`, `Symbol`, or node ID `String`, preserving `Latent` and
selection/conditioned styling as well as `MixedGraph` bidirected edges inside
plates with automatic curved edge routing, gap-aware outer label alignment, and
tightened plate bounds. For an explicit `HierarchicalUnrolling`, load
CausalDynamics to enable `dagplot_hierarchical(unrolling; by = :unit)`. Choose
`by = :cluster` to include the shared cluster node and its units in one plate
per cluster. The layout accepts one membership per vertex. Use a small unrolling
to inspect cross-unit edges before extending the model to the full cohort.
