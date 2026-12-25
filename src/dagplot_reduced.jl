# SPDX-License-Identifier: MIT

const _TRANSITIVE_REDUCTION_WARNING =
    " (visual-only transitive reduction; not causally equivalent)"

"""
    _transitive_reduction_dag(g::Graphs.AbstractGraph) -> SimpleDiGraph{Int}

Compute the unique transitive reduction of an acyclic directed graph `g`,
removing each directed edge `u → v` whenever another directed path of length ≥ 2
exists from `u` to `v`.
"""
function _transitive_reduction_dag(g::Graphs.AbstractGraph)
    n = Graphs.nv(g)
    reduced = Graphs.SimpleDiGraph(n)
    n == 0 && return reduced

    order = Graphs.topological_sort_by_dfs(g)
    strict_reach = [falses(n) for _ in 1:n]

    for u in Iterators.reverse(order)
        nbrs = Graphs.outneighbors(g, u)
        isempty(nbrs) && continue

        indirect = falses(n)
        for w in nbrs
            indirect .|= strict_reach[w]
        end

        reach_u = strict_reach[u]
        for v in nbrs
            if !indirect[v]
                Graphs.add_edge!(reduced, u, v)
            end
            reach_u[v] = true
            reach_u .|= strict_reach[v]
        end
    end

    return reduced
end

function _apply_transitive_reduction(g::MixedGraph)
    Graphs.is_directed(g.directed) && is_dag(g.directed) || return (g, false)
    reduced_dir = _transitive_reduction_dag(g.directed)
    return (MixedGraph(reduced_dir, copy(g.bidirected)), true)
end

function _apply_transitive_reduction(g::Graphs.AbstractGraph)
    Graphs.is_directed(g) && is_dag(g) || return (g, false)
    return (_transitive_reduction_dag(g), true)
end

function _reduced_plot_title(title, applied_reduction::Bool, warn_noncausal::Bool)
    (applied_reduction && warn_noncausal) || return title
    if title === nothing
        return strip(_TRANSITIVE_REDUCTION_WARNING)
    end
    title_str = string(title)
    isempty(strip(title_str)) && return strip(_TRANSITIVE_REDUCTION_WARNING)
    return string(title_str, _TRANSITIVE_REDUCTION_WARNING)
end

"""
    dagplot_reduced(g::Union{AbstractGraph, MixedGraph};
                    transitive_reduction::Bool = false,
                    warn_noncausal::Bool = true,
                    labels = nothing,
                    title = nothing,
                    kwargs...) -> (fig, ax, p)

Plot `g` via [`dagplot`](@ref), optionally applying a visual-only transitive
reduction to directed edges when `transitive_reduction = true`.

When `transitive_reduction = true` and `g` is acyclic, every directed edge
`u → v` that is also connected by another directed path of length ``\\ge 2`` from
`u` to `v` is omitted for visual clarity, while any bidirected edges of a
[`MixedGraph`](@ref) are preserved unchanged. Because transitive reduction alters
direct causal links and is **not** causally equivalent to the original graph,
`" (visual-only transitive reduction; not causally equivalent)"` is appended to
the plot title unless `warn_noncausal = false`.

`CausalDynamics.jl` extends `dagplot_reduced(::CausalGraph)` and
`dagplot_reduced(::TemporalUnrolling)` with `keep`, `groups`, `query`, and
`allow_cycles` via `CausalDynamicsDAGMakieExt`.
"""
function dagplot_reduced(
    g::Union{Graphs.AbstractGraph, MixedGraph};
    transitive_reduction::Bool = false,
    warn_noncausal::Bool = true,
    labels = nothing,
    title = nothing,
    kwargs...,
)
    reduced_g, applied = if transitive_reduction
        _apply_transitive_reduction(g)
    else
        (g, false)
    end
    plot_title = _reduced_plot_title(title, applied, warn_noncausal)
    return dagplot(reduced_g; labels = labels, title = plot_title, kwargs...)
end
