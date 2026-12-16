# Causal highlighting

DAGMakie highlights paths and adjustment sets that you already computed.
Ancestor / adjustment colouring follows dagitty-style roles (Textor et al.,
2016, [IJE](https://doi.org/10.1093/ije/dyw341)). **Identification algorithms**
live in [CausalInference.jl](https://github.com/mschauer/CausalInference.jl)
(or [CausalDynamics.jl](https://github.com/SimonAB/CausalDynamics.jl) façades).
Pass the resulting sets into the plot helpers — the core package does not pull
CausalInference; load it when you want registry identification helpers alongside
GraphMakie **≥0.6** (supported since CausalInference **0.19.4**).

```@example causal
using Graphs, DAGMakie, CairoMakie

g, labels = confounding_graph(["Z", "X", "Y"])

# From CausalInference.find_min_backdoor_adjustment(g, 2, 3) — or hard-code Z
adjustment = Set([1])

fig, ax, p = dagplot_backdoor(g, 2, 3; adjustment = adjustment, labels = labels)
fig
```

`dagplot_adjustment` accepts an explicit set the same way:

```@example causal-auto
using Graphs, DAGMakie, CairoMakie

g, labels = confounding_graph(["Z", "X", "Y"])
fig, ax, p = dagplot_adjustment(g, 2, 3; adjustment = Set([1]), labels = labels)
fig
```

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

### Default vs `color_by` (confounding triangle)

Same graph, plain steel-blue nodes versus dagitty-style roles. Here ``Z`` is an
ancestor of both exposure ``X`` and outcome ``Y`` (indian red).

```@example causal-smart-compare
using Graphs, DAGMakie, CairoMakie

g, labels = confounding_graph(["Z", "X", "Y"])

fig = with_theme(dag_theme()) do
    fig = Figure(size = (900, 360))
    ax1 = Axis(fig[1, 1], title = "Default")
    ax2 = Axis(fig[1, 2], title = "color_by = :ancestors")
    dagplot!(ax1, g; labels = labels)
    dagplot!(ax2, g; color_by = :ancestors, exposure = 2, outcome = 3, labels = labels)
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

`color_by=:adjustment` keeps the ancestor colours and draws a thicker dark-red
outline on adjustment nodes. Pass `adjustment=` explicitly when CausalInference
is not loaded (as in this documentation build).

```@example causal-smart-adj
using Graphs, DAGMakie, CairoMakie

g, labels = confounding_graph(["Z", "X", "Y"])

fig = with_theme(dag_theme()) do
    fig, ax, p = dagplot(g;
        color_by = :adjustment,
        exposure = 2,
        outcome = 3,
        adjustment = Set([1]),  # Z
        labels = labels,
    )
    ax.title = "color_by = :adjustment (Z emphasised)"
    fig
end
fig
```

With CausalInference available in your environment you can omit `adjustment`
and let the extension compute a minimal backdoor set:

```julia
using CausalInference  # activates DAGMakieCausalInferenceExt
fig, ax, p = dagplot(g; color_by = :adjustment, exposure = 2, outcome = 3, labels = labels)
```

That call draws the same emphasis as below (for this DAG the extension returns
``\{Z\}``). Because `docs/Project.toml` omits optional weak dependencies such
as `CausalInference` (which supports `GraphMakie 0.6` from version `0.19.4`
onwards), this example passes the equivalent explicit adjustment set:

```@example causal-smart-adj-auto
using Graphs, DAGMakie, CairoMakie

g, labels = confounding_graph(["Z", "X", "Y"])

fig = with_theme(dag_theme()) do
    fig, ax, p = dagplot(g;
        color_by = :adjustment,
        exposure = 2,
        outcome = 3,
        adjustment = Set([1]),  # same as find_min_backdoor_adjustment(g, 2, 3)
        labels = labels,
    )
    ax.title = "color_by = :adjustment (Z from backdoor set)"
    fig
end
fig
```

## d-Separation titles

Pass `separated` from `dsep` / `d_separated` for axis labels. Defaults are a
Makie MathTeX **title** (``X \perp Y \mid Z``) plus a plain **subtitle**
(`d-separated` / `d-connected`) via [`dsep_axis_title`](@ref) /
[`dsep_axis_subtitle`](@ref). MathTeXEngine cannot load LaTeX package macros
such as ``\indep``, so the gloss stays outside the maths. Use a **fork**
``X ← Z → Y`` (no direct ``X → Y``): conditioning on ``Z`` d-separates ``X`` and
``Y``. A confounding triangle with ``X → Y`` keeps them d-connected.

```@example causal-dsep
using Graphs, DAGMakie, CairoMakie

g, labels = fork_graph(["X", "Z", "Y"])  # X ← Z → Y
fig, ax, p = dagplot_dsep(g, 1, 3, Set([2]); separated = true, labels = labels)
fig
```

Combine `color_by` colours with a d-separation title when teaching forks:

```@example causal-dsep-smart
using Graphs, DAGMakie, CairoMakie

g, labels = fork_graph(["X", "Z", "Y"])
fig = with_theme(dag_theme()) do
    fig, ax, p = dagplot(g;
        color_by = :ancestors,
        exposure = 1,
        outcome = 3,
        labels = labels,
    )
    apply_dsep_axis_labels!(ax, true, 1, 3, Set([2]); labels = labels)
    fig
end
fig
```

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
