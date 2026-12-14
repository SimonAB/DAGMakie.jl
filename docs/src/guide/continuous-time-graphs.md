# Continuous-time graphs

Suppose we measure parasite burden ``P`` and immune activity ``I`` a day
apart. Burden stimulates immune activity and immune activity reduces burden.
Where should the feedback arrows go if the only values shown are those at
the two visits?

A process graph shows direct influences between whole processes. A time-split
graph retains the paths between visits. Marginalising those paths leaves a
sampled graph [as in Boeken & Mooij, Definitions 10–11](https://arxiv.org/html/2406.01161v4#S5).
For the assumptions behind causal reasoning with these systems, see
[Boeken & Mooij (2026), §§5–7](https://arxiv.org/html/2607.12140v3).

Here the state is a continuous Markov diffusion with reciprocal drift
dependence, independent initial coordinates and independent Brownian drivers.
A fluctuation in either coordinate can reach both endpoints during the day.
We draw the possible routes explicitly. DAGMakie displays the supplied edges.
The `diffusion_graphs` function in CausalDynamics.jl constructs these views
from the drift and noise matrices of a linear diffusion.

```@example continuous-time-graphs
using Graphs, DAGMakie, CairoMakie, Makie

process = SimpleDiGraph(2)
add_edge!(process, 1, 2)  # P → I
add_edge!(process, 2, 1)  # I → P

split = SimpleDiGraph(6)
for edge in ((1, 3), (2, 4), (3, 4), (4, 3), (3, 5), (4, 6))
    add_edge!(split, edge...)
end

sampled_directed = SimpleDiGraph(4)
for edge in ((1, 3), (1, 4), (2, 3), (2, 4))
    add_edge!(sampled_directed, edge...)
end
sampled = MixedGraph(sampled_directed, [(3, 4)])

positions_process = Point2f[(-1.1, 0), (1.1, 0)]
positions_split = Point2f[(-2.2, 0.9), (-2.2, -0.9), (0, 0.9), (0, -0.9), (2.2, 0.9), (2.2, -0.9)]
positions_sampled = Point2f[(-1.8, 0.9), (-1.8, -0.9), (1.8, 0.9), (1.8, -0.9)]

fig = Figure(size = (1200, 380))
ax1 = Axis(fig[1, 1], title = "Process graph")
ax2 = Axis(fig[1, 2], title = "Time-split graph")
ax3 = Axis(fig[1, 3], title = "Sampled graph")

dagplot!(ax1, process; labels = ["P", "I"], layout = positions_process,
    layout_mode = :cyclic, label_position = :inner, node_color = :steelblue,
    nlabels_color = :white)
dagplot!(ax2, split;
    labels = ["P₀", "I₀", "P(0,1)", "I(0,1)", "P₁", "I₁"],
    layout = positions_split, label_position = :inner, node_color = :steelblue,
    nlabels_color = :white)
dagplot!(ax3, sampled;
    labels = ["P₀", "I₀", "P₁", "I₁"],
    layout = positions_sampled, label_position = :inner, node_color = :steelblue,
    nlabels_color = :white,
    bidirected_color = :darkorange, bidirected_curvature = 0.45)

fig
```

In the time-split panel, each initial value points to its own interval segment,
the segments point to one another because the drifts are coupled, and each
segment points to its own endpoint. In the sampled panel, all four directed
arrows are retained as possible endpoint dependencies, while the bidirected
edge records possible residual association induced over the interval.
The orange edge allows for correlated innovations even when the original
drivers are independent. Whether a particular covariance vanishes depends on
the coefficients and the time between visits. The drawing alone cannot
establish identification.

See [time-indexed and mixed temporal layouts](skeletons_and_time.md) for
display conventions when plotting time-indexed nodes.

## Nonlinear path graph adapters

`dagplot_path_graph(CausalDynamics.path_graph(model))` draws the supplied process graph;
`CausalDynamics.path_graph(time_split(model, partition))`, `CausalDynamics.path_graph(subsample(model, times))`
and `CausalDynamics.path_graph(marginalise(model, eliminated))` use the same display adapter
for the DSCM transformations of
[Boeken & Mooij, Definitions 10–13](https://arxiv.org/html/2406.01161v4#S5).
Node glyphs follow `value_representation`, independently of referent identity
and temporal multiplicity. Colours distinguish strongly connected components.
Pass `witness=report.walk` or `blocked=[...]` to mark vertices from an externally
checked separation report. These annotations do not perform separation tests.
For example, draw the original graph, the augmented graph for a proposed
exchange and the acyclification separately. Only the original graph represents
the generating mechanisms.

```julia
using DAGMakie, CausalDynamics, CairoMakie
pg = CausalDynamics.path_graph(dscm_example())
rule = check_do_rule(pg, PathEffectQuery(outcome=:P, intervention=:I), 2)
dagplot_path_graph(pg)
dagplot_path_graph(CausalDynamics.path_graph(pg, rule); witness=rule.separation.walk)
dagplot_path_graph(CausalDynamics.path_graph(pg, acyclify(pg)))
```

```@docs
path_graph_data
dagplot_path_graph
```
