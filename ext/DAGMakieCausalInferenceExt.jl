# SPDX-License-Identifier: MIT

"""
    DAGMakieCausalInferenceExt

Helpers used by DAGMakie convenience plots when CausalInference.jl is loaded.
"""
module DAGMakieCausalInferenceExt

using DAGMakie
using CausalInference
using Graphs: AbstractGraph, SimpleGraph, nv, ne, edges, src, dst, has_edge, has_path,
    add_edge!, add_vertex!, outneighbors, rem_edge!, inneighbors, all_simple_paths

"""Return d-separation status via CausalInference.dsep."""
function dsep_status(g::AbstractGraph, x::Int, y::Int, z::Set{Int})
    return CausalInference.dsep(g, x, y, z)
end

"""Minimal backdoor adjustment set as `Set{Int}` (empty if none / not needed)."""
function min_backdoor_adjustment(g::AbstractGraph, treatment::Int, outcome::Int)
    adj = CausalInference.find_min_backdoor_adjustment(g, treatment, outcome)
    return adj === false ? Set{Int}() : Set{Int}(adj)
end

"""Ancestor sets of treatment and outcome via CausalInference.ancestors."""
function ancestor_sets(g::AbstractGraph, treatment::Int, outcome::Int)
    ax = CausalInference.ancestors(g, Set([treatment]))
    ay = CausalInference.ancestors(g, Set([outcome]))
    return (Set{Int}(ax), Set{Int}(ay))
end

function evaluate_state_query(
    state, exposure, outcome, latent_ids;
    max_path_nodes::Int = 40,
    max_path_edges::Int = max(160, 4 * max_path_nodes),
)
    (; graph, id_to_idx) = DAGMakie.derive_graph(state)
    ids = state.semantics.order
    x, y = id_to_idx[exposure], id_to_idx[outcome]
    conditioning = Set(id_to_idx[id] for id in state.query.conditioning)
    latent = Set(id_to_idx[id] for id in latent_ids)
    for edge in state.semantics.edges
        edge.edge_type === DAGMakie.Bidirected || continue
        # Each bidirected edge denotes its own implicit common cause.
        add_vertex!(graph)
        common_cause = nv(graph)
        add_edge!(graph, common_cause, id_to_idx[edge.src])
        add_edge!(graph, common_cause, id_to_idx[edge.dst])
        push!(latent, common_cause)
    end

    intervened = Set(id_to_idx[id] for id in state.query.intervention_preview)
    for v in intervened
        for parent in copy(inneighbors(graph, v))
            rem_edge!(graph, parent, v)
        end
    end
    surgery_note = if isempty(state.query.intervention_preview)
        nothing
    else
        labels = [state.semantics.nodes[id].label for id in state.query.intervention_preview]
        "Evaluated under graphical do(" * join(labels, ", ") * ") surgery."
    end

    observed = setdiff(Set(1:length(ids)), Set([x, y]), latent)
    estimand = state.query.estimand
    if estimand === :direct
        return _evaluate_direct_query(
            graph, ids, x, y, conditioning, latent, observed;
            surgery_note, max_path_nodes, max_path_edges,
        )
    elseif estimand === :indirect
        return _evaluate_indirect_query(
            graph, ids, x, y, conditioning, latent, observed;
            surgery_note, max_path_nodes, max_path_edges,
        )
    end
    backdoor_graph = copy(graph)
    for child in outneighbors(graph, x)
        rem_edge!(backdoor_graph, x, child)
    end
    diagnostics = String[]
    surgery_note !== nothing && push!(diagnostics, surgery_note)
    d_separated = CausalInference.dsep(graph, x, y, conditioning)
    paths = query_paths(
        graph, ids, x, y, conditioning, latent, diagnostics;
        max_path_nodes, max_path_edges,
    )
    if !isempty(conditioning) && !CausalInference.test_covariate_adjustment(graph, x, y, conditioning)
        desc_x = setdiff(CausalInference.descendants(graph, Set([x])), Set([x]))
        anc_y = setdiff(CausalInference.ancestors(graph, Set([y])), Set([y]))
        causal_mediators = intersect(desc_x, anc_y)
        desc_y = setdiff(CausalInference.descendants(graph, Set([y])), Set([y]))
        if !isempty(intersect(conditioning, causal_mediators))
            push!(diagnostics, "Conditioning on a mediator blocks a causal path (overcontrol bias).")
        elseif !isempty(causal_mediators) &&
                !isempty(intersect(conditioning, CausalInference.descendants(graph, causal_mediators)))
            push!(diagnostics, "Conditioning on a descendant of a mediator induces overcontrol bias.")
        end
        if !isempty(intersect(conditioning, desc_y))
            push!(diagnostics, "Conditioning on a descendant of the outcome induces selection / case-control bias.")
        end
        push!(diagnostics, "The selected conditioning set fails the total-effect adjustment criterion.")
    end

    # An instrument is relevant and d-separated from Y after deleting X's
    # outgoing arrows. This is an unconditional graphical screen.
    instruments = NodeID[
        ids[z] for z in sort!(collect(observed))
        if has_path(graph, z, x) && CausalInference.dsep(backdoor_graph, z, y, Set{Int}())
    ]
    if !isempty(instruments)
        push!(diagnostics, "Instrument candidates require additional assumptions to identify an effect.")
    end

    required = Set{Int}()
    adjustment = CausalInference.find_min_backdoor_adjustment(graph, x, y, required, observed)
    strategy = :backdoor
    if adjustment === false
        adjustment = CausalInference.find_min_covariate_adjustment(graph, x, y, required, observed)
        strategy = :covariate_adjustment
    end
    if adjustment !== false
        adjustment = _prune_minimal_adjustment(graph, backdoor_graph, x, y, Set{Int}(adjustment), strategy)
    end
    adjustment_sets = adjustment === false ? Vector{NodeID}[] :
        [ids[sort!(collect(adjustment))]]
    mediators = NodeID[]
    status, identification_status = :identified, :identified
    if adjustment === false
        frontdoor = CausalInference.find_min_frontdoor_adjustment(graph, x, y, required, observed)
        if frontdoor !== false && !isempty(frontdoor)
            strategy = :frontdoor
            mediators = ids[sort!(collect(frontdoor))]
        elseif has_edge(graph, x, y) &&
                any(u -> isempty(inneighbors(graph, u)) && has_edge(graph, u, y),
                    intersect(inneighbors(graph, x), latent))
            # The direct effect plus a hidden common parent forms the two-node
            # bow hedge (Shpitser and Pearl, AAAI 2006, Theorem 4).
            strategy = :bow_hedge
            status, identification_status = :not_identifiable, :proved_nonidentifiable
            push!(diagnostics, "A direct effect and an unmeasured common cause form a bow hedge.")
        else
            strategy = :none
            status, identification_status = :unsupported, :not_identified_by_procedure
            push!(diagnostics, "Not identified by backdoor, covariate-adjustment, or frontdoor criteria (may still be identifiable via general do-calculus).")
        end
    end

    result = DAGMakie._query_result(;
        status, identification_status, strategy, adjustment_sets, mediators, instruments,
        paths..., diagnostics, d_separated,
    )
    dynamics = Base.get_extension(DAGMakie, :DAGMakieCausalDynamicsQueryExt)
    certificate = dynamics === nothing ? nothing :
        dynamics.identification_certificate(graph, ids, latent, exposure, outcome, result)
    return merge(result, (; certificate))
end

function _prune_minimal_adjustment(graph, backdoor_graph, x::Int, y::Int, adj::Set{Int}, strategy::Symbol)
    pruned = copy(adj)
    for v in sort!(collect(adj); rev = true)
        candidate = setdiff(pruned, (v,))
        valid = strategy === :backdoor ?
            CausalInference.dsep(backdoor_graph, x, y, candidate) :
            CausalInference.test_covariate_adjustment(graph, x, y, candidate)
        if valid
            delete!(pruned, v)
        end
    end
    return pruned
end

function _evaluate_direct_query(
    graph, ids, x::Int, y::Int, conditioning::Set{Int}, latent::Set{Int}, observed::Set{Int};
    surgery_note::Union{Nothing, String} = nothing,
    max_path_nodes::Int = 40,
    max_path_edges::Int = max(160, 4 * max_path_nodes),
)
    diagnostics = String[]
    surgery_note !== nothing && push!(diagnostics, surgery_note)
    d_separated = CausalInference.dsep(graph, x, y, conditioning)
    paths = query_paths(
        graph, ids, x, y, conditioning, latent, diagnostics;
        mode = :direct, max_path_nodes, max_path_edges,
    )
    if !has_edge(graph, x, y)
        return DAGMakie._query_result(;
            status = :identified,
            identification_status = :identified,
            strategy = :direct_zero,
            adjustment_sets = [NodeID[]],
            paths..., diagnostics, d_separated,
        )
    end

    direct_graph = copy(graph)
    rem_edge!(direct_graph, x, y)
    desc_y = setdiff(CausalInference.descendants(graph, Set([y])), Set([y]))
    allowed = setdiff(observed, desc_y)

    if !isempty(conditioning)
        if !isempty(intersect(conditioning, desc_y))
            push!(diagnostics, "Conditioning on a descendant of the outcome induces selection / case-control bias.")
        end
        if !isempty(intersect(conditioning, desc_y)) || !CausalInference.dsep(direct_graph, x, y, conditioning)
            push!(diagnostics, "The selected conditioning set fails the direct-effect adjustment criterion.")
        end
    end

    # Tian, Paz & Pearl (1998) / van der Zander et al. (2019): a d-separator in
    # `allowed` exists iff (An_H({x, y}) ∩ allowed) \ {x, y} d-separates x and y in H.
    anc_xy = CausalInference.ancestors(direct_graph, Set([x, y]))
    z_star = setdiff(intersect(anc_xy, allowed), Set([x, y]))
    if CausalInference.dsep(direct_graph, x, y, z_star)
        pruned = copy(z_star)
        for v in sort!(collect(z_star); rev = true)
            candidate = setdiff(pruned, (v,))
            if CausalInference.dsep(direct_graph, x, y, candidate)
                delete!(pruned, v)
            end
        end
        desc_x = setdiff(CausalInference.descendants(graph, Set([x])), Set([x]))
        direct_mediators = intersect(pruned, desc_x)
        return DAGMakie._query_result(;
            status = :identified,
            identification_status = :identified,
            strategy = :direct_adjustment,
            adjustment_sets = [ids[sort!(collect(pruned))]],
            mediators = ids[sort!(collect(direct_mediators))],
            paths..., diagnostics, d_separated,
        )
    end

    push!(diagnostics, "Direct effect is not identifiable by covariate adjustment (e.g. unmeasured confounding of the exposure, mediator, or outcome).")
    return DAGMakie._query_result(;
        status = :unsupported,
        identification_status = :not_identified_by_procedure,
        strategy = :none,
        paths..., diagnostics, d_separated,
    )
end

function _evaluate_indirect_query(
    graph, ids, x::Int, y::Int, conditioning::Set{Int}, latent::Set{Int}, observed::Set{Int};
    surgery_note::Union{Nothing, String} = nothing,
    max_path_nodes::Int = 40,
    max_path_edges::Int = max(160, 4 * max_path_nodes),
)
    diagnostics = String[]
    surgery_note !== nothing && push!(diagnostics, surgery_note)
    d_separated = CausalInference.dsep(graph, x, y, conditioning)
    paths = query_paths(
        graph, ids, x, y, conditioning, latent, diagnostics;
        mode = :indirect, max_path_nodes, max_path_edges,
    )

    desc_x = setdiff(CausalInference.descendants(graph, Set([x])), Set([x]))
    anc_y = setdiff(CausalInference.ancestors(graph, Set([y])), Set([y]))
    med_set = intersect(desc_x, anc_y)
    if isempty(med_set)
        return DAGMakie._query_result(;
            status = :identified,
            identification_status = :identified,
            strategy = :indirect_zero,
            adjustment_sets = [NodeID[]],
            paths..., diagnostics, d_separated,
        )
    end

    if any(m -> !(m in observed), med_set)
        push!(diagnostics, "An unmeasured mediator prevents identification via Pearl's mediation formula.")
        return DAGMakie._query_result(;
            status = :unsupported,
            identification_status = :not_identified_by_procedure,
            strategy = :none,
            paths..., diagnostics, d_separated,
        )
    end

    # Build mutilated graphs for Pearl's sequential ignorability (mediation formula):
    # (1) G_{\underline{X}} for X-Y and X-M confounding given pre-treatment W
    # (2) G_{\underline{M}} for M-Y confounding given {X} ∪ W
    g_no_x = copy(graph)
    for child in copy(outneighbors(graph, x))
        rem_edge!(g_no_x, x, child)
    end
    g_no_m = copy(graph)
    for m in med_set
        for child in copy(outneighbors(graph, m))
            rem_edge!(g_no_m, m, child)
        end
    end

    valid_w(wset) =
        CausalInference.dsep(g_no_x, x, y, wset) &&
        all(m -> CausalInference.dsep(g_no_x, x, m, wset), med_set) &&
        all(m -> CausalInference.dsep(g_no_m, m, y, union(wset, Set([x]))), med_set)

    desc_y = setdiff(CausalInference.descendants(graph, Set([y])), Set([y]))
    pre_allowed = setdiff(observed, desc_x, desc_y)
    anc_all = CausalInference.ancestors(graph, union(Set([x, y]), med_set))
    w_star = setdiff(intersect(pre_allowed, anc_all), union(Set([x, y]), med_set))

    if valid_w(w_star)
        pruned = copy(w_star)
        for v in sort!(collect(w_star); rev = true)
            candidate = setdiff(pruned, (v,))
            if valid_w(candidate)
                delete!(pruned, v)
            end
        end
        return DAGMakie._query_result(;
            status = :identified,
            identification_status = :identified,
            strategy = :mediation_formula,
            adjustment_sets = [ids[sort!(collect(pruned))]],
            mediators = ids[sort!(collect(med_set))],
            paths..., diagnostics, d_separated,
        )
    end

    push!(diagnostics, "Natural indirect effect is not identifiable by Pearl's mediation formula (e.g. unmeasured exposure–mediator, exposure–outcome, or mediator–outcome confounding).")
    return DAGMakie._query_result(;
        status = :unsupported,
        identification_status = :not_identified_by_procedure,
        strategy = :none,
        mediators = ids[sort!(collect(med_set))],
        paths..., diagnostics, d_separated,
    )
end

function _bfs_excluding(g::SimpleGraph, start::Int, excluded::Int)
    visited = falses(nv(g))
    start == excluded && return visited
    visited[start] = true
    queue = Int[start]
    head = 1
    while head <= length(queue)
        u = queue[head]
        head += 1
        for v in outneighbors(g, u)
            (v == excluded || visited[v]) && continue
            visited[v] = true
            push!(queue, v)
        end
    end
    return visited
end

function _prune_path_skeleton(skeleton::SimpleGraph, x::Int, y::Int)
    keep = _bfs_excluding(skeleton, x, y) .& _bfs_excluding(skeleton, y, x)
    keep[x] = true
    keep[y] = true
    pruned = SimpleGraph(nv(skeleton))
    for e in edges(skeleton)
        u, v = src(e), dst(e)
        (keep[u] && keep[v]) && add_edge!(pruned, u, v)
    end
    queue = Int[v for v in 1:nv(pruned) if v != x && v != y && length(outneighbors(pruned, v)) == 1]
    while !isempty(queue)
        v = pop!(queue)
        for u in copy(outneighbors(pruned, v))
            rem_edge!(pruned, v, u)
            if u != x && u != y && length(outneighbors(pruned, u)) == 1
                push!(queue, u)
            end
        end
    end
    return pruned
end

function query_paths(
    graph, ids, x, y, conditioning, latent, diagnostics;
    mode::Symbol = :total,
    max_path_nodes::Int = 40,
    max_path_edges::Int = max(160, 4 * max_path_nodes),
)
    open_paths, blocked_paths = Vector{NodeID}[], Vector{NodeID}[]
    open_edges, causal_edges, biasing_edges, blocked_edges =
        DAGMakie.DAGPathEdge[], DAGMakie.DAGPathEdge[], DAGMakie.DAGPathEdge[], DAGMakie.DAGPathEdge[]
    paths = (; open_paths, blocked_paths, open_edges, causal_edges, biasing_edges, blocked_edges)
    if nv(graph) > max_path_nodes || ne(graph) > max_path_edges
        push!(diagnostics, "Path display omitted for this graph size. The d-separation result still applies.")
        return paths
    end
    ancestors = CausalInference.ancestors(graph, conditioning)
    opened_collider = false
    opened_selection_collider = false
    open_latent_backdoor = false
    skeleton = SimpleGraph(graph)
    has_path(skeleton, x, y) || return paths
    pruned_skeleton = _prune_path_skeleton(skeleton, x, y)
    candidate_paths = Vector{Int}[]
    seen_paths = Set{Vector{Int}}()
    if has_path(graph, x, y)
        for path in all_simple_paths(graph, x, y)
            if !(path in seen_paths)
                push!(seen_paths, path)
                push!(candidate_paths, path)
                length(candidate_paths) >= 32 && break
            end
        end
    end
    truncated = false
    for path in all_simple_paths(pruned_skeleton, x, y)
        path in seen_paths && continue
        if length(candidate_paths) >= 128
            truncated = true
            break
        end
        push!(seen_paths, path)
        push!(candidate_paths, path)
    end
    truncated && push!(diagnostics, "Path display shows the first 128 paths.")
    for path in candidate_paths
        colliders = [
            path[i] for i in 2:length(path)-1
            if has_edge(graph, path[i-1], path[i]) && has_edge(graph, path[i+1], path[i])
        ]
        is_open = all(in(ancestors), colliders) &&
            all(z -> z in colliders || z ∉ conditioning, @view(path[2:end-1]))
        is_directed_causal = all(i -> has_edge(graph, path[i], path[i+1]), 1:length(path)-1)
        is_direct_edge = length(path) == 2 && has_edge(graph, path[1], path[2])
        is_causal = mode === :direct ? is_direct_edge :
            mode === :indirect ? (is_directed_causal && !is_direct_edge) :
            is_directed_causal
        if is_open && has_edge(graph, path[2], x)
            opened_collider |= !isempty(colliders)
            open_latent_backdoor |= any(in(latent), path)
        elseif is_open && !is_directed_causal && !isempty(colliders)
            opened_selection_collider = true
        end
        visible = NodeID[ids[z] for z in path if z <= length(ids)]
        push!(is_open ? open_paths : blocked_paths, visible)
        append_path_edges!(is_open ? open_edges : blocked_edges, graph, ids, path)
        if is_open
            if is_causal
                append_path_edges!(causal_edges, graph, ids, path)
            elseif !(mode === :indirect && is_direct_edge)
                append_path_edges!(biasing_edges, graph, ids, path)
            end
        end
    end
    if opened_collider
        push!(diagnostics, "Conditioning opens a collider on a backdoor path. This can induce M-bias.")
    end
    if opened_selection_collider
        push!(diagnostics, "Conditioning opens a post-treatment collider on a non-causal path (selection bias).")
    end
    if open_latent_backdoor
        push!(diagnostics, "An open backdoor path passes through an unmeasured variable.")
    end
    unique!(open_edges)
    unique!(causal_edges)
    unique!(biasing_edges)
    unique!(blocked_edges)
    return paths
end

function append_path_edges!(edges, graph, ids, path)
    n = length(ids)
    for index in 1:length(path)-1
        a, b = path[index], path[index+1]
        a > n && continue
        if b > n
            left, right = minmax(a, path[index+2])
            push!(edges, (ids[left], ids[right], DAGMakie.Bidirected))
        elseif has_edge(graph, a, b)
            push!(edges, (ids[a], ids[b], DAGMakie.Directed))
        else
            push!(edges, (ids[b], ids[a], DAGMakie.Directed))
        end
    end
    return edges
end

end # module
