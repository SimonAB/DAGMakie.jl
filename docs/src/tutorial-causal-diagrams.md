# Draw the observational and intervention graphs

```@meta
CurrentModule = DAGMakie
```

Consider the effect of setting baseline parasite burden to a low level on
30-day survival. This tutorial draws the study assumptions, then compares the
observational graph with the graph under intervention. To use the same graph to
choose adjustment variables and estimate a survival contrast, see the
[CausalDynamics adjustment tutorial](https://simonab.github.io/CausalDynamics.jl/dev/tutorial-adjustment/).

## Declare the graph by name

Use `@dag` when the scientific assumptions consist of variables and arrows.
This names the variables directly and records the exposure and outcome roles.
The declaration supplies structure, rather than executable mechanisms or an
identified causal effect.

```@example named-causal-diagram
using DAGMakie, CairoMakie
nothing # hide
```

```@example named-causal-diagram
study = @dag begin
    W → A
    W → M
    W → Y
    A → M → Y
    A → Y
    A → C
    Y → C
    exposure = A
    outcome = Y
end
for (name, position) in ("W" => (2, 2.6), "A" => (0, 0), "M" => (2, 0.95),
        "Y" => (4, 0), "C" => (2, -1.3))
    apply_command!(study, MoveNode(NodeID(name), position))
end
fig, _, _ = dagplot(study; label_position = :inner)
fig
```

Here `W` is age, `A` burden, `M` an immune marker, `Y` survival and `C` capture.
For a model with structural assignments that can generate observations and
counterfactuals, use CausalDynamics `@scm` and `Do`; see
[Authoring and interchange](guide/authoring.md).

## Encode the study assumptions

We represent age class by `W`, baseline burden by `A`, the subsequent immune
marker by `M`, survival by `Y` and capture at the end of follow-up by `C`.
Age may influence burden, immune response and survival. Burden may affect
survival directly and through the immune response. Burden and survival status
may both influence whether an animal is recaptured.

Graph surgery and explicit coordinates work on a `Graphs.jl` graph with integer
vertices. [`derive_graph`](@ref) returns that graph from the declaration above,
together with a map from names to vertices.

```@example named-causal-diagram
using Graphs

(; graph, id_to_idx) = derive_graph(study)
g = graph
W, A, M, Y, C = (id_to_idx[NodeID(name)] for name in ("W", "A", "M", "Y", "C"))
labels = ["W", "A", "M", "Y", "C"]  # vertex order
nothing # hide
```

The node labels follow vertex order. Read ``A \leftarrow W \rightarrow Y`` as a
potential source of confounding. The mediated path ``A \rightarrow M \rightarrow Y``
and the collider ``A \rightarrow C \leftarrow Y`` both matter when choosing
which variables to condition on. [Cinelli, Forney & Pearl (2024)](https://doi.org/10.1177/00491241221099552)

## Show which assignment changes

### Inspect the changed edges

The intervention sets `A` to a specified low burden. In the intervention
graph, the assignment of `A` no longer depends on `W`. The model retains all
other arrows, including the routes from burden to survival. This is the
graphical representation of replacing the assignment for one variable in a
structural causal model. [Pearl (1995), Definition 2](https://doi.org/10.1093/biomet/82.4.669)

```@example named-causal-diagram
g_do = do_surgery(g, A)

@assert has_edge(g, W, A)
@assert !has_edge(g_do, W, A)
@assert ne(g_do) == ne(g) - 1
@assert has_edge(g_do, A, M) && has_edge(g_do, M, Y)
@assert has_edge(g_do, A, Y)
nothing # hide
```

### Plot both graphs at the same coordinates

Pass the original `g` to [`dagplot_intervention`](@ref) so it can draw the
removed arrow as a dashed overlay. Use the same coordinates and marker sizes
in both plots to make the change easy to see.

```@example named-causal-diagram
plot_options = (; labels, label_position = :inner,
    layout = Point2f[(2, 2.6), (0, 0), (2, 0.95), (4, 0), (2, -1.3)],
    figure_size = (440, 290), node_size = 28, arrow_size = 8)

observational, axis, _ = dagplot(g; plot_options...)
axis.title = "Observational DAG"

intervention = Intervention(A; value = "A = low")
intervened, _, _ = dagplot_intervention(g, intervention; plot_options...,
    show_removed_edges = true, removed_edge_color = :dimgray)
nothing # hide
```

## Compare the diagrams

Switch between the two views. The dashed arrow in the intervention view shows
where age previously affected burden. The arrow ``W \rightarrow Y`` remains
because the intervention sets burden and leaves the survival assignment intact.

```@raw html
<div id="causal-diagram-comparison">
  <details name="burden-diagram" open>
    <summary>Observational graph</summary>
    <p>A solid arrow points from age W to burden A.</p>
```

```@example named-causal-diagram
observational # hide
```

```@raw html
  </details>
  <details name="burden-diagram">
    <summary>Graph under intervention</summary>
    <p>A dashed arrow marks the removal of the edge from W to A. The solid causal paths from A to Y remain.</p>
```

```@example named-causal-diagram
intervened # hide
```

```@raw html
  </details>
</div>
```

## Use the graph in the analysis

The same drawing represents setting burden to a high level if the intervention
sets the same variable and changes only its assigned value. Different assigned
values can produce different outcomes. The diagram represents which parents
enter each assignment, while an executable model needs the assignments themselves.

- [Intervention diagrams](guide/interventions.md) explains overlays and shared
  layouts. [Highlighting and interventions](api/highlighting_and_do.md) documents
  copying, mutation and plot labels.
- [Define and identify the survival contrast in CausalDynamics](https://simonab.github.io/CausalDynamics.jl/dev/tutorial-adjustment/)
  before interpreting an observational comparison.
- [Unroll and simulate a graph in CausalWorkbench](https://simonab.github.io/CausalWorkbench.jl/dev/tutorial-temporal/)
  when the question concerns an intervention at a specified time and its later effects.
