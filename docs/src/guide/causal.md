# Causal highlighting

DAGMakie highlights paths and adjustment sets that you already computed.
Ancestor / adjustment colouring follows dagitty-style roles (Textor et al.,
2016, [IJE](https://doi.org/10.1093/ije/dyw341)). **Identification algorithms**
live in [CausalInference.jl](https://github.com/mschauer/CausalInference.jl)
(or [CausalDynamics.jl](https://github.com/SimonAB/CausalDynamics.jl) façades).
Pass the resulting sets into the plot helpers — the core package does not pull
CausalInference; load it when you want registry identification helpers alongside
GraphMakie **≥0.6** (supported since CausalInference **0.19.4**).

Declare the graph and its query roles with [`@dag`](@ref). With CausalDynamics
loaded, [`dagplot_backdoor`](@ref) reads those roles and computes the adjustment
set, so no vertex indices are needed:

```@example causal
using CausalDynamics, DAGMakie, CairoMakie

model = @dag begin
    Z → X → Y
    Z → Y
    exposure = X
    outcome = Y
end

fig, ax, p = dagplot_backdoor(model)
fig
```

Pass `adjustment = (:Z,)` to highlight a set you chose yourself.

!!! warning "Unmeasured confounding needs CausalDynamics 0.10.5 or later"
    In earlier releases, the named methods omit bidirected
    (`↔`) arcs and do not apply the `latent` role, so their result can be wrong
    for a model with unmeasured confounding. Version 0.10.5 respects both, or
    throw `ArgumentError` where they cannot.

A `Graphs.jl` graph is also accepted, with integer vertices and an explicit set:
`dagplot_backdoor(g, 2, 3; adjustment = Set([1]), labels = labels)`.
[`dagplot_adjustment`](@ref) takes the same integer form.

## Smart / dagitty-style colours

Pass `color_by=:ancestors` with `exposure` and `outcome` to colour nodes
like [dagitty](https://www.dagitty.net/) “highlight ancestors”. Variables outside the
ancestral closure of exposure ∪ outcome are grayed out; shared ancestors (often
on backdoors) are marked in red.

| Colour | Role |
|--------|------|
| Seagreen | Exposure |
| Royal blue | Outcome |
| Medium seagreen | Ancestor of exposure only |
| Steel blue | Ancestor of outcome only |
| Indian red | Ancestor of both |
| Light gray | Outside the ancestral closure |

Ancestor sets use CausalInference.jl when it is loaded; otherwise Graphs reverse-BFS.
`color_by=:adjustment` also thickens a backdoor adjustment set (needs CausalInference,
or pass `adjustment=`).

### Query roles vs `color_by` (confounding triangle)

The same model, showing its query roles and then dagitty-style ancestor roles.
Here ``Z`` is an ancestor of both exposure ``X`` and outcome ``Y`` (indian red).

```@example causal-smart-compare
using DAGMakie, CairoMakie

model = @dag begin
    Z → X → Y
    Z → Y
    exposure = X
    outcome = Y
end

fig = with_theme(dag_theme()) do
    fig = Figure(size = (900, 360))
    ax1 = Axis(fig[1, 1], title = "Query roles")
    ax2 = Axis(fig[1, 2], title = "color_by = :ancestors")
    dagplot!(ax1, model)
    dagplot!(ax2, model; color_by = :ancestors)
    fig
end
fig
```

### Full role palette

A slightly richer DAG shows every ancestor role at once: ``A`` affects only the
exposure, ``B`` only the outcome, ``Z`` both, and ``W`` is irrelevant.

```@example causal-smart-roles
using DAGMakie, CairoMakie
nothing # hide
```

```@example causal-smart-roles
# A → X ← Z → Y ← B, X → Y; W isolated
model = @dag begin
    A → X
    Z → X
    Z → Y
    B → Y
    X → Y
    W
    exposure = X
    outcome = Y
end
(; graph, id_to_idx) = derive_graph(model)
roles = classify_smart_roles(graph, id_to_idx[NodeID("X")], id_to_idx[NodeID("Y")])
@show roles

fig = with_theme(dag_theme()) do
    # Place X below the Z→Y chord so A→X and Z→X do not cross it.
    positions = (
        "A" => (0.0, -2.7),
        "Z" => (0.0, -0.9),
        "B" => (0.0, 0.9),
        "X" => (2.6, -2.2),  # below Z→Y so parent edges do not cross it
        "Y" => (5.2, 0.0),
        "W" => (0.0, 2.7),
    )
    for (name, pos) in positions
        apply_command!(model, MoveNode(NodeID(name), pos))
    end
    fig, ax, p = dagplot(model;
        color_by = :ancestors,
        figure_size = (700, 420),
    )
    ax.title = "A: anc. exposure · B: anc. outcome · Z: both · W: irrelevant"
    fig
end
fig
```

### Emphasise an adjustment set

`color_by = :adjustment` keeps the ancestor colours and draws a thicker dark-red
outline on adjustment nodes. For a `DAGState`, the `conditioning` role supplies
that set:

```@example causal-smart-adj
using DAGMakie, CairoMakie

model = @dag begin
    Z → X → Y
    Z → Y
    exposure = X
    outcome = Y
    conditioning = Z
end

fig = with_theme(dag_theme()) do
    fig, ax, p = dagplot(model; color_by = :adjustment)
    ax.title = "color_by = :adjustment (Z emphasised)"
    fig
end
fig
```

For a `Graphs.jl` graph, pass `exposure`, `outcome` and `adjustment` as vertex
indices. With CausalInference loaded you may omit `adjustment`, and the
extension computes a minimal backdoor set:

```julia
using CausalInference  # activates DAGMakieCausalInferenceExt
g, labels = confounding_graph(["Z", "X", "Y"])
fig, ax, p = dagplot(g; color_by = :adjustment, exposure = 2, outcome = 3, labels = labels)
```

## d-Separation titles

[`dagplot_dsep`](@ref) titles the panel with a Makie MathTeX statement
(``X \perp Y \mid Z``) and a plain subtitle (`d-separated` / `d-connected`),
formatted by [`dsep_axis_title`](@ref) and [`dsep_axis_subtitle`](@ref).
MathTeXEngine cannot load LaTeX package macros such as ``\indep``, so the gloss
stays outside the maths. With CausalDynamics loaded, name the variables and the
separation status is computed for you. In the fork ``X \leftarrow Z \rightarrow Y``,
conditioning on ``Z`` d-separates ``X`` and ``Y``:

```@example causal-dsep
using CausalDynamics, DAGMakie, CairoMakie

fork = @dag begin
    X
    Z
    Y
    Z → X
    Z → Y
end

fig, ax, p = dagplot_dsep(fork, :X, :Y, (:Z,))
fig
```

For a `Graphs.jl` graph, supply the status from your own check:
`dagplot_dsep(g, 1, 3, Set([2]); separated = true, labels = labels)`.

## Display a CausalDynamics identification result

When CausalDynamics and DAGMakie are loaded, call
`CausalDynamics.plot_identification_result(g, result; node_names)` on the
graph used to establish the result. Use the same index-to-name map as
`identify`. For an unrolled temporal graph, construct that map with
`Symbol(temporal_node_label(unrolling, i))` for each vertex `i`.

Blue marks treatment and red marks outcome. Green marks an adjustment variable.
Gold marks a mediator. Purple marks an intermediate confounder or a declared
proximal latent variable. Orange marks an instrument or treatment-inducing
proxy and teal marks a domain node or an outcome-inducing proxy. Read the colour
alongside the strategy and identification status in the title. Query roles
can be shown for failed identification, while the status records the result
of the graphical check. See the [CausalDynamics plotting API](https://simonab.github.io/CausalDynamics.jl/dev/api/utils/).
