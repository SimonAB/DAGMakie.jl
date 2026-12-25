# Complex and Large DAGs

Unrolled temporal DAGs and multi-level study diagrams routinely reach 20 to 60+
nodes across occasions and hierarchies. That full resolution is essential for
graphical identification and estimation planning, yet it is often unreadable in
manuscript figures or talks. Hand-drawing a simplified version by eye risks
silent drift from the executable causal model.

`DAGMakie.jl` and `CausalDynamics.jl` provide four principled ways to visualise
and simplify complex graphs directly from the canonical specification—while
keeping explicit boundaries between **causally equivalent reductions** and
**visual-only summaries**.

## Choosing a reduction or layout strategy

| Strategy | Function(s) | Preserves ``m``-separations & ID? | Best use |
|---|---|---|---|
| **Exact latent projection** | `CausalDynamics.latent_project`, [`dagplot_reduced`](@ref) (`keep` / `query`) | **Yes** (Verma & Pearl, 1990) | Query-focused figures, observed-only CI falsification, subgraph-scoped identification and estimation |
| **Quotient / macro-node contraction** | `CausalDynamics.contract_groups`, [`dagplot_reduced`](@ref) (`groups`) | Only if acyclic & abstraction-consistent | Collapsing time slices or modules into macro-nodes; diagnosing induced feedback pairs |
| **Hierarchical plate layout** | [`dagplot_hierarchical`](@ref), [`hierarchical_plate_layout`](@ref) | **Yes** (no nodes removed) | Nested cluster/unit designs (e.g. individuals within sites or grids) |
| **Transitive reduction** | `CausalDynamics.transitive_reduction`, [`dagplot_reduced`](@ref) (`transitive_reduction = true`) | **No** (visual-only) | Presentation skeletons where direct edges shadowed by longer paths clutter the display |

---

## 1. Exact Verma–Pearl latent projection

Given a directed acyclic graph (or ADMG with bidirected edges) over vertices
``V``, marginalising out a subset ``M = V \setminus K`` leaves an acyclic
directed mixed graph (ADMG) over the kept nodes ``K`` (Verma & Pearl, 1990).
Directed edges capture paths through ``M`` from one kept node to another, while
induced bidirected ``\leftrightarrow`` arcs capture all unmeasured confounding
paths created by marginalising ``M``.

When `CausalDynamics.jl` is loaded alongside `DAGMakie.jl`,
[`dagplot_reduced`](@ref) accepts a `CausalGraph` or `TemporalUnrolling` with
either an explicit `keep` vector or a `query` (`TotalEffectQuery` or
`TemporalEffectQuery`):

```@example complex_dags
using DAGMakie, CausalDynamics, CairoMakie

spec = TemporalDAGSpec(
    nodes = [
        TemporalNodeSpec(:G; temporal_support = GlobalSupport()),
        TemporalNodeSpec(:W; temporal_support = PointwiseSupport()),
        TemporalNodeSpec(:A; temporal_support = PointwiseSupport()),
        TemporalNodeSpec(:Y; temporal_support = PointwiseSupport()),
    ],
    edges = [
        LaggedEdge(:G, :W, 0), LaggedEdge(:G, :A, 0), LaggedEdge(:G, :Y, 0),
        LaggedEdge(:W, :A, 0), LaggedEdge(:W, :Y, 0), LaggedEdge(:A, :Y, 0),
        LaggedEdge(:W, :W, 1), LaggedEdge(:A, :A, 1), LaggedEdge(:Y, :Y, 1),
        LaggedEdge(:A, :W, 1), LaggedEdge(:Y, :W, 1),
    ],
)
u = unroll_temporal_dag(spec, 3)

# Project the 13-node unrolling onto the exact query-relevant ADMG for A[3] -> Y[3]
q = TemporalEffectQuery(:A, :Y, 3, 3)
fig_proj, _, _ = dagplot_reduced(
    u;
    query = q,
    title = "Exact Verma–Pearl projection for A[3] → Y[3]",
    figure_size = (720, 380),
)
fig_proj
```

Notice that any confounding induced by marginalising earlier occasions appears
automatically as dashed bidirected ``\leftrightarrow`` edges—never silently
erased.

---

## 2. Quotient / macro-node contraction

When communicating the high-level architecture of a dynamical model, you may
want to collapse all occasions of each variable into a single macro-node.
`CausalDynamics.contract_groups` computes the sparse quotient adjacency
``A^{\mathrm{quot}} = \operatorname{bool}(P A P^\top) \odot (1 - I)`` and
immediately checks whether collapsing time induces directed cycles or mutual
feedback pairs (``A^{\mathrm{quot}} \odot (A^{\mathrm{quot}})^\top \neq 0``).

By default `allow_cycles = false` throws an `ArgumentError` if contraction
induces a cycle, preventing accidental cyclic interpretation. Setting
`allow_cycles = true` returns the quotient graph together with its
`feedback_pairs` and `is_acyclic` flag:

```@example complex_dags
groups = [
    :G => [:G],
    :W => [Symbol("W[$t]") for t in 0:3],
    :A => [Symbol("A[$t]") for t in 0:3],
    :Y => [Symbol("Y[$t]") for t in 0:3],
]
quot = contract_groups(u, groups; allow_cycles = true)
quot.is_acyclic, quot.feedback_pairs
```

Here, collapsing `t = 0:3` surfaces the cross-lagged feedback between `W` and
`A` / `Y` explicitly rather than hiding it.

---

## 3. Visual-only transitive reduction

Even after projection or grouping, dense graphs can have many direct edges that
are shadowed by longer directed paths (e.g. ``A \to B \to C`` alongside
``A \to C``). Passing `transitive_reduction = true` to [`dagplot_reduced`](@ref)
removes those redundant transitive directed edges while preserving all
bidirected ``\leftrightarrow`` arcs.

Because removing a direct edge changes direct/indirect mediation pathways and
conditional independences, [`dagplot_reduced`](@ref) automatically appends a
non-causal-equivalence warning to the figure title (disable only when you state
the caveat in your caption with `warn_noncausal = false`):

```@example complex_dags
using Graphs

g = SimpleDiGraph(4)
for (u, v) in [(1, 2), (2, 3), (3, 4), (1, 3), (1, 4), (2, 4)]
    add_edge!(g, u, v)
end
mg = MixedGraph(g, [(2, 4)])

fig_tr, _, _ = dagplot_reduced(
    mg;
    transitive_reduction = true,
    labels = ["X", "M₁", "M₂", "Y"],
    title = "Dense chain",
    figure_size = (680, 340),
)
fig_tr
```

---

## 4. Hierarchical plate layouts

When complexity comes from nested structure (repeated units within clusters or
sites) rather than deep temporal chains, [`dagplot_hierarchical`](@ref) keeps
every variable visible while grouping cluster-level globals above unit-level
plates, with automatic curved routing and tight bounding limits. See
[Basic plotting](basic.md) for plate-layout options and `DAGState` styling
(latent nodes, selection boxes, and bidirected arcs inside plates).

---

## Using reduced subgraphs for inference and estimation

Not all reductions are safe outside visualisation:

- **Exact latent projection (`latent_project`) is safe for identification and
  estimation.** Because Verma–Pearl projection preserves all ``m``-separations
  and non-parametric identification criteria over ``K``, you can:
  1. **Run observed-only conditional-independence tests:** marginalise out
     unmeasured variables to obtain the exact testable independences over the
     columns actually recorded in a dataset.
  2. **Scope estimation to measured subgraphs:** projecting onto available
     covariates surfaces induced ``\leftrightarrow`` arcs whenever an omitted
     variable creates unmeasured confounding—signalling immediately whether
     backdoor adjustment holds or whether frontdoor, instrumental-variable,
     proximal, or sensitivity-bound methods are needed.
  3. **Accelerate identification on large unrollings:** running Shpitser–Pearl
     `identify` on a 6–10 node projected ADMG yields the same identification
     result as the full 50+ node unrolling at a fraction of the cost.
- **Quotient contraction (`contract_groups`)** is valid for causal inference
  only when the quotient is acyclic and the grouped nodes satisfy causal
  abstraction consistency; otherwise treat it as a structural summary.
- **Transitive reduction (`transitive_reduction = true`)** is **strictly
  visual-only**. Never pass a transitively reduced graph to `identify`,
  mediation decomposition (NDE/NIE), or backdoor adjustment.

## References

- Verma, T., & Pearl, J. (1990). Equivalence and synthesis of causal models.
  *Proceedings of the Sixth Annual Conference on Uncertainty in Artificial
  Intelligence (UAI)*, 255–270.
