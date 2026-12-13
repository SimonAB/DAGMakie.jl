# Observation and recording

An animal misses the reference test at the second visit and returns at the
third. The instrument reading is available throughout. Distinguish the outcome
``Y_t`` before recording, auxiliary reading ``X_t``, decision ``R_t`` to
record the reference result, and reference record ``Y_t^*``. If ``R_t=1``
the record contains ``Y_t``. Otherwise it contains `missing`, and the outcome
and its causal arrows stay in the graph.

The graph below declares passive testing. Infection causes the instrument
reading and determines the reference result when it is recorded. The recording
decision also determines that record. A design in which current infection
directly influences the decision is shown separately below.

```@example observation
using DAGMakie, CairoMakie, Graphs

roles = [:auxiliary, :outcome, :record, :recording]
graph = SimpleDiGraph(length(roles))
for (src, dst) in [(2, 1), (2, 3), (4, 3)]
    add_edge!(graph, src, dst)
end
styles = observation_style.(roles)
visit_options = (;
    labels = ["Xₜ", "Yₜ", "Yₜ*", "Rₜ"],
    layout = Point2f[(0, 1), (0, 0), (2, 0), (2, 1)],
    node_color = getproperty.(styles, :color),
    node_strokecolor = getproperty.(styles, :strokecolor),
    node_strokewidth = getproperty.(styles, :strokewidth),
    figure_size = (450, 250),
)
fig, _, _ = dagplot(graph; visit_options...)
fig
```

If current infection directly affects whether a reference test is recorded,
declare the additional arrow for that design.

```@example observation
preferential = copy(graph)
add_edge!(preferential, 2, 4)  # Yₜ → Rₜ
fig, _, _ = dagplot(preferential; visit_options...)
fig
```

Here model time ``t=0`` is baseline and ``t=1`` is the first follow-up. The
recording decision can depend on an earlier reference record. This animal was
observed by design at baseline (◆), missed its reference test at ``t=1`` (×),
and had a recorded result at ``t=2`` (●). Brackets and heavier outlines mark
the two visits required for a pair from baseline to the first follow-up. The
pair is unavailable for this animal. Its third-visit record can still
contribute to a third-visit prevalence estimate.

```@example observation
times = 0:2
node_keys = [(role, t) for t in times for role in roles]
base_labels = [symbol * subscript * suffix for subscript in ["₀", "₁", "₂"]
               for (symbol, suffix) in [("X", ""), ("Y", ""), ("Y", "*"), ("R", "")]]
temporal_graph = SimpleDiGraph(length(node_keys))
for (j, t) in enumerate(times)
    offset = length(roles) * (j - 1)
    for edge in edges(graph)
        add_edge!(temporal_graph, offset + src(edge), offset + dst(edge))
    end
    if t > first(times)
        add_edge!(temporal_graph, offset - 1, offset + 4)  # Previous record → decision
        add_edge!(temporal_graph, offset - 2, offset + 2)  # Previous outcome → outcome
    end
end

status_at = Dict(0 => :structural, 1 => :missing, 2 => :recorded)
selected_times = Set([0, 1])
annotations = [(; role,
    status = role === :record ? status_at[t] : nothing,
    selected = t in selected_times) for (role, t) in node_keys]
styles = [observation_style(a.role; a.status, a.selected) for a in annotations]
labels = map(base_labels, styles) do label, style
    annotated = label * style.suffix
    style.selected ? "[" * annotated * "]" : annotated
end

fig, _, _ = dagplot_temporal(temporal_graph, node_keys;
    labels,
    node_color = getproperty.(styles, :color),
    node_strokecolor = getproperty.(styles, :strokecolor),
    node_strokewidth = getproperty.(styles, :strokewidth),
    dx = 3.0,
    figure_size = (720, 370),
)
fig
```

For a monochrome figure, pass `monochrome = true` to [`observation_style`](@ref).
Both the symbols and the selected-visit brackets carry through to the figure.
At narrow widths you can wrap a long label by hand and set label alignment,
distance and padding explicitly.

```@example observation
mono = [observation_style(a.role; a.status, a.selected, monochrome = true)
        for a in annotations]
narrow_labels = copy(labels)
narrow_labels[end] = "R₂ reference\ntesting decision"
aligns = compute_auto_label_aligns(temporal_graph, temporal_layout(node_keys; dx = 3.0))
aligns[end] = (:center, :top)
narrow, _, _ = dagplot_temporal(temporal_graph, node_keys;
    labels = narrow_labels,
    node_color = getproperty.(mono, :color),
    node_strokecolor = getproperty.(mono, :strokecolor),
    node_strokewidth = getproperty.(mono, :strokewidth),
    label_position = :inner,
    nlabels_align = aligns,
    nlabels_distance = 15,
    nlabels_color = :black,
    nlabels_fontsize = 13,
    node_size = 14,
    padding = 0.35,
    dx = 3.0,
    figure_size = (380, 450),
)
narrow
```

If your temporal graph has declared supports and value representations, pass
them to [`dagplot_temporal`](@ref) as usual. The masks supply labels and styles
for the existing vertices, so their support, representation and referent stay
with their original node.

## Analysis view and Studio

Keep the score beside the instrument in the analysis view. For example, label
the two columns **Instrument reading** ``X_t`` and **Predicted probability**
``\widehat{\pi}_t=\widehat f(X_t)``. There is no prediction node or arrow in
this graph. A score that affects care needs a declared variable and mechanism.

In a local Studio session, pass these same annotations keyed by stable
[`NodeID`](@ref) values. The recipe uses plain Graphs.jl data so it also works
without CausalDynamics.

```@example observation
state = DAGState()
ids = [NodeID("$(role)_$t") for (role, t) in node_keys]
for (id, label, position) in zip(ids, base_labels, temporal_layout(node_keys; dx = 3.0))
    apply_command!(state, AddNode(id, label; position = Tuple(position)))
end
for edge in edges(temporal_graph)
    apply_command!(state, AddEdge(ids[src(edge)], ids[dst(edge)]))
end
observation = Dict(zip(ids, annotations))
nothing # hide
```

```julia
using Bonito
server = dag_studio(state; observation)
```

Open `http://127.0.0.1:8090` while the Julia session is active. Studio displays
the annotation on the canvas. Graph code, queries and the graph's SVG and PDF
downloads describe the underlying graph. To save an annotated SVG, use
`save("observation.svg", fig)` with the figure from `dagplot_temporal`.
Call `close(server)` when finished.

In the local CausalWorkbench drawer, choosing a subject and a target displays
the mapped visits on the canvas. If several model times map to the same
template node, its annotation lists the times individually. When a mapping
omits a separate reference-record node, `ref.` beside the outcome node
identifies the status of the record. Changing or clearing the mapping removes
these annotations. The canvas receives the mapped node IDs and annotations
for each model time. Brackets mark the visits selected for the target. When
eligibility has been evaluated, ✓ and ⊘ mark whether a visit can supply an
observed contribution to that target.

The notation follows the book's [incomplete observation convention](https://simonab.github.io/causal-dynamics-book/concept-reference-tables.html#incomplete-observation-notation).
